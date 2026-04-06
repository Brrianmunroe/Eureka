//
//  SpeechRecognitionManager.swift
//  Eureka
//

import AVFoundation
import Combine
import Speech
import SwiftUI
import UIKit

/// Specific reason a recording was stopped by the system (not user-initiated).
/// Consumed by the UI layer to show the appropriate full-screen error screen.
enum RecordingInterruptionKind: Equatable {
    case incomingCall
    case lowBattery
    case lowStorage
    case maxLength
    case corruptedAudio
}

@MainActor
final class SpeechRecognitionManager: ObservableObject {
    @Published var isRecording = false
    @Published var transcript = ""
    @Published var errorMessage: String?
    @Published var voiceLevel: CGFloat = 0
    /// Set by the manager when the system interrupts a recording. UI should observe this and show the matching error screen.
    @Published var recordingInterruptionKind: RecordingInterruptionKind?

    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private static let speechFloorDB: Float = -52
    private static let speechCeilingDB: Float = -10
    private static let noiseGateLevel: CGFloat = 6
    private static let attackSmoothing: CGFloat = 0.35
    private static let releaseSmoothing: CGFloat = 0.10

    /// Maximum recording duration before auto-stopping (10 minutes).
    private static let maxRecordingSeconds: TimeInterval = 600
    /// Battery level below which recording is auto-stopped (20%).
    private static let lowBatteryThreshold: Float = 0.20
    /// Minimum available disk space required to start recording (50 MB).
    private static let lowStorageBytesThreshold: Int64 = 50 * 1_024 * 1_024

    /// True while we are tearing down after the user tapped to stop. `SFSpeechRecognizer` often reports an error for this (e.g. cancel); that should not be shown as a failure.
    private var endingSessionByUserChoice = false

    /// Draft already captured before this recognition task (one "thread" until the user taps cancel).
    private var accumulatedPrefix = ""

    private var audioSessionInterruptionObserver: NSObjectProtocol?
    private var batteryLevelObserver: NSObjectProtocol?
    private var maxLengthTimer: Task<Void, Never>?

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

        // Refuse to start if disk space is critically low.
        if hasCriticallyLowStorage() {
            recordingInterruptionKind = .lowStorage
            return
        }

        errorMessage = nil
        recordingInterruptionKind = nil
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
                        let sessionAlreadyEnded = !self.isRecording
                        self.endingSessionByUserChoice = false
                        if userStopped || benign || sessionAlreadyEnded {
                            if self.isRecording {
                                self.tearDownRecognitionSession()
                            }
                            return
                        }
                        self.tearDownRecognitionSession()
                        self.recordingInterruptionKind = .corruptedAudio
                    }
                }
            }

            let format = inputNode.outputFormat(forBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                guard let self else { return }
                self.recognitionRequest?.append(buffer)
                let rawLevel = Self.voiceLevelFromAudioBuffer(buffer)
                let gatedLevel: CGFloat = rawLevel <= Self.noiseGateLevel ? 0 : rawLevel
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    let alpha = gatedLevel > self.voiceLevel ? Self.attackSmoothing : Self.releaseSmoothing
                    self.voiceLevel += (gatedLevel - self.voiceLevel) * alpha
                }
            }

            engine.prepare()
            try engine.start()
            voiceLevel = 0
            isRecording = true

            subscribeToAudioSessionInterruptions()
            startBatteryMonitoring()
            startMaxLengthTimer()
        } catch {
            errorMessage = "We couldn't start recording. Tap to try again."
        }
    }

    func stopRecording() {
        endingSessionByUserChoice = true
        tearDownRecognitionSession()
    }

    private func tearDownRecognitionSession() {
        cancelMaxLengthTimer()
        removeSystemObservers()

        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        audioEngine = nil
        recognitionRequest = nil
        recognitionTask = nil
        isRecording = false
        voiceLevel = 0
    }

    // MARK: - System Interruption Detection

    private func subscribeToAudioSessionInterruptions() {
        audioSessionInterruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard
                let self,
                let typeValue = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                let type = AVAudioSession.InterruptionType(rawValue: typeValue),
                type == .began
            else { return }
            Task { @MainActor [weak self] in
                guard let self, self.isRecording else { return }
                self.tearDownRecognitionSession()
                self.recordingInterruptionKind = .incomingCall
            }
        }
    }

    private func startBatteryMonitoring() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        // Check immediately in case battery is already low when recording starts.
        checkBatteryLevel()
        batteryLevelObserver = NotificationCenter.default.addObserver(
            forName: UIDevice.batteryLevelDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor [weak self] in
                self?.checkBatteryLevel()
            }
        }
    }

    private func checkBatteryLevel() {
        guard isRecording else { return }
        let level = UIDevice.current.batteryLevel
        // batteryLevel is -1 when monitoring is disabled or state is unknown.
        guard level >= 0, level < Self.lowBatteryThreshold else { return }
        tearDownRecognitionSession()
        recordingInterruptionKind = .lowBattery
    }

    private func startMaxLengthTimer() {
        cancelMaxLengthTimer()
        maxLengthTimer = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.maxRecordingSeconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, self.isRecording else { return }
                self.tearDownRecognitionSession()
                self.recordingInterruptionKind = .maxLength
            }
        }
    }

    private func cancelMaxLengthTimer() {
        maxLengthTimer?.cancel()
        maxLengthTimer = nil
    }

    private func removeSystemObservers() {
        if let observer = audioSessionInterruptionObserver {
            NotificationCenter.default.removeObserver(observer)
            audioSessionInterruptionObserver = nil
        }
        if let observer = batteryLevelObserver {
            NotificationCenter.default.removeObserver(observer)
            batteryLevelObserver = nil
        }
        UIDevice.current.isBatteryMonitoringEnabled = false
    }

    private func hasCriticallyLowStorage() -> Bool {
        guard let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return false }
        let available = (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage) ?? Int64.max
        return available < Self.lowStorageBytesThreshold
    }

    // MARK: - Transcript Accumulation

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

    /// Converts raw mic PCM into a user-friendly loudness range (0...100) for voice-reactive UI.
    private static func voiceLevelFromAudioBuffer(_ buffer: AVAudioPCMBuffer) -> CGFloat {
        guard let channelData = buffer.floatChannelData?[0] else { return 0 }
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return 0 }

        var sum: Float = 0
        for i in 0..<frameCount {
            let sample = channelData[i]
            sum += sample * sample
        }

        let rms = sqrt(sum / Float(frameCount))
        let db = 20 * log10(max(rms, 0.000_01))
        let normalized = (db - Self.speechFloorDB) / (Self.speechCeilingDB - Self.speechFloorDB)
        let clamped = min(max(normalized, 0), 1)
        return CGFloat(clamped * 100)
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
        recordingInterruptionKind = nil
    }
}
