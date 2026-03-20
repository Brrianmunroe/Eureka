//
//  SpeechRecognitionManager.swift
//  Eureka
//

import AVFoundation
import Combine
import Speech
import SwiftUI

@MainActor
final class SpeechRecognitionManager: ObservableObject {
    @Published var isRecording = false
    @Published var transcript = ""
    @Published var errorMessage: String?

    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))

    /// True while we are tearing down after the user tapped to stop. `SFSpeechRecognizer` often reports an error for this (e.g. cancel); that should not be shown as a failure.
    private var endingSessionByUserChoice = false

    /// Draft already captured before this recognition task (one "thread" until the user taps cancel).
    private var accumulatedPrefix = ""

    /// True when speech recognition is available on this device (locale and hardware).
    var isSpeechRecognitionAvailable: Bool {
        speechRecognizer != nil
    }

    func requestAuthorization() async -> Bool {
        guard speechRecognizer != nil else {
            errorMessage = "Speech recognition isn't available on this device. Try a different device or check that your language is supported."
            return false
        }

        let speechStatus = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }

        guard speechStatus == .authorized else {
            switch speechStatus {
            case .denied:
                errorMessage = "Speech recognition was denied. Open Settings → Eureka → Speech Recognition to enable."
            case .restricted:
                errorMessage = "Speech recognition isn't available on this device."
            case .notDetermined:
                errorMessage = "Speech recognition wasn't authorized."
            default:
                errorMessage = "Speech recognition isn't available. Open Settings → Eureka to check permissions."
            }
            return false
        }

        let audioStatus = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            AVAudioApplication.requestRecordPermission { allowed in
                continuation.resume(returning: allowed)
            }
        }

        guard audioStatus else {
            errorMessage = "Microphone access is required. Go to Settings > Privacy > Microphone to enable it."
            return false
        }

        return true
    }

    func startRecording() {
        guard speechRecognizer != nil else {
            errorMessage = "Speech recognition not available."
            return
        }

        errorMessage = nil
        accumulatedPrefix = transcript
        endingSessionByUserChoice = false

        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

            let engine = AVAudioEngine()
            audioEngine = engine
            let inputNode = engine.inputNode

            recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
            guard let recognitionRequest else {
                errorMessage = "Could not create recognition request."
                return
            }
            recognitionRequest.shouldReportPartialResults = true

            recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let result {
                        self.applySessionTranscript(result.bestTranscription.formattedString)
                    }
                    if let error {
                        let userStopped = self.endingSessionByUserChoice
                        let benign = self.isBenignEndOfSpeechSession(error)
                        // After the user stops, teardown runs first; any later task callback is stale.
                        let sessionAlreadyEnded = !self.isRecording
                        self.endingSessionByUserChoice = false
                        if userStopped || benign || sessionAlreadyEnded {
                            if self.isRecording {
                                self.tearDownRecognitionSession()
                            }
                            return
                        }
                        self.tearDownRecognitionSession()
                        self.errorMessage =
                            "Speech recognition stopped unexpectedly. Tap the screen to try again."
                    }
                }
            }

            let format = inputNode.outputFormat(forBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                self?.recognitionRequest?.append(buffer)
            }

            engine.prepare()
            try engine.start()
            isRecording = true
        } catch {
            errorMessage = "We couldn't start recording. Tap to try again."
        }
    }

    func stopRecording() {
        endingSessionByUserChoice = true
        tearDownRecognitionSession()
    }

    private func tearDownRecognitionSession() {
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        audioEngine = nil
        recognitionRequest = nil
        recognitionTask = nil
        isRecording = false
    }

    /// Combines `accumulatedPrefix` (draft before this take) with the live session string. Never wipes prior text with an empty callback.
    private func applySessionTranscript(_ sessionText: String) {
        let sessionTrimmed = sessionText.trimmingCharacters(in: .whitespacesAndNewlines)
        if sessionTrimmed.isEmpty {
            let prefixTrimmed = accumulatedPrefix.trimmingCharacters(in: .whitespacesAndNewlines)
            if !prefixTrimmed.isEmpty {
                transcript = accumulatedPrefix
            }
            return
        }

        let prefixTrimmed = accumulatedPrefix.trimmingCharacters(in: .whitespacesAndNewlines)
        if prefixTrimmed.isEmpty {
            transcript = sessionText
        } else {
            transcript = accumulatedPrefix + "\n\n" + sessionText
        }
    }

    /// System "errors" when the request is cancelled or ended after `endAudio` / task cancel — not user-actionable failures.
    private func isBenignEndOfSpeechSession(_ error: Error) -> Bool {
        let ns = error as NSError
        let domain = ns.domain
        let code = ns.code
        if domain == "kAFAssistantErrorDomain" || domain.contains("Assistant") {
            // 216 = request canceled; 203 appears on some OS versions when ending recognition.
            return code == 216 || code == 203
        }
        return false
    }

    /// Restores a persisted draft. `accumulatedPrefix` matches `transcript` so the next take appends with a blank line, same as continuous capture.
    func restoreDraft(_ text: String) {
        errorMessage = nil
        transcript = text
        accumulatedPrefix = text
    }

    /// Stops recording if active and clears the transcript. Use when the user discards the current idea.
    func discardAndReset() {
        if isRecording {
            stopRecording()
        }
        transcript = ""
        accumulatedPrefix = ""
        errorMessage = nil
    }
}
