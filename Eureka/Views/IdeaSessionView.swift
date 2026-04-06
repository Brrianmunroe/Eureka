import SwiftUI

enum SessionError {
    case recordingInterrupted
    case micDenied
    case noAudio
    case speechUnavailable
    case synthesisNoInternet
}

struct IdeaSessionView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var speechManager = SpeechRecognitionManager()
    @State private var isSynthesisActive = false
    @State private var sessionError: SessionError?

    private let placeholderText = "Press record and start talking through your idea."
    private let recordButtonHeight: CGFloat = 44

    var body: some View {
        if let error = sessionError {
            errorStateView(for: error)
        } else {
            normalBody
        }
    }

    private var normalBody: some View {
        VStack(spacing: 0) {
            header

            Spacer()

            OrbView(
                state: speechManager.isRecording ? .listening : .idle,
                voiceLevel: speechManager.voiceLevel
            )

            Spacer()
                .frame(height: 24)

            transcriptSection

            Spacer()

            controls
        }
        .navigationBarBackButtonHidden()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(EurekaSemanticColor.background)
        .onChange(of: speechManager.errorMessage) { _, newError in
            if newError != nil, sessionError == nil {
                sessionError = sessionErrorFromSpeechError()
            }
        }
    }

    private func errorStateView(for error: SessionError) -> EurekaOrbErrorView {
        switch error {
        case .recordingInterrupted:
            return EurekaOrbErrorView(
                message: "Recording was interrupted.\nYour audio has been auto-saved.",
                primaryTitle: "Resume",
                primaryAction: { sessionError = nil; toggleRecording() },
                secondaryTitle: "Discard",
                secondaryAction: { dismiss() }
            )
        case .micDenied:
            return EurekaOrbErrorView(
                message: "Microphone access is required.\nGo to Settings > Privacy > Microphone to enable it.",
                primaryTitle: "Open Settings",
                primaryAction: {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                },
                secondaryTitle: "Retry",
                secondaryAction: { sessionError = nil }
            )
        case .noAudio:
            return EurekaOrbErrorView(
                message: "We couldn't detect any audio.\nMake sure your mic isn't blocked and try again.",
                primaryTitle: "Retry",
                primaryAction: { sessionError = nil },
                secondaryTitle: "Cancel",
                secondaryAction: { dismiss() }
            )
        case .speechUnavailable:
            return EurekaOrbErrorView(
                message: "Speech recognition isn't available on this device.\nTry a different device or check that your language is supported.",
                primaryTitle: "Retry",
                primaryAction: { sessionError = nil },
                secondaryTitle: "Cancel",
                secondaryAction: { dismiss() }
            )
        case .synthesisNoInternet:
            return EurekaOrbErrorView(
                message: "No internet connection. Your recording is saved.\nReconnect and tap Retry to generate your summary.",
                primaryTitle: "Retry",
                primaryAction: { sessionError = nil; Task { await synthesize() } },
                secondaryTitle: "Save Raw Notes",
                secondaryAction: { dismiss() }
            )
        }
    }

    private func sessionErrorFromSpeechError() -> SessionError {
        if !speechManager.isSpeechRecognitionAvailable {
            return .speechUnavailable
        }
        let msg = speechManager.errorMessage ?? ""
        if msg.contains("Microphone") || msg.contains("microphone") {
            return .micDenied
        }
        return .noAudio
    }

    private var header: some View {
        HStack {
            EurekaIconButton(
                icon: .arrowLeft,
                accessibilityLabel: "Close",
                iconFrameAlignment: .leading,
                action: { dismiss() }
            )
            Spacer()
            Text("New idea")
                .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)
            Spacer()
            Color.clear.frame(width: EurekaSize.touchTarget)
        }
        .padding(EurekaSpacing.md)
    }

    private var transcriptSection: some View {
        Text(speechManager.transcript.isEmpty ? placeholderText : speechManager.transcript)
            .foregroundStyle(speechManager.transcript.isEmpty ? Color.secondary : Color.primary)
            .font(EurekaTypography.body.font)
            .lineSpacing(EurekaTypography.body.lineSpacing)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
    }

    private var controls: some View {
        VStack(spacing: 12) {
            Button(action: toggleRecording) {
                Text(speechManager.isRecording ? "Stop" : "Record")
                    .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textInverse)
                    .frame(maxWidth: .infinity)
                    .frame(height: recordButtonHeight)
                    .background(speechManager.isRecording ? Color.red : Color.accentColor)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)

            Button {
                Task { await synthesize() }
            } label: {
                Text("Finish & synthesize")
                    .font(EurekaTypography.bodySemibold.font)
                    .lineSpacing(EurekaTypography.bodySemibold.lineSpacing)
                    .foregroundStyle(speechManager.transcript.isEmpty || isSynthesisActive ? Color.secondary : Color.accentColor)
                    .frame(maxWidth: .infinity)
                    .frame(height: recordButtonHeight)
                    .background(Color.accentColor.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .disabled(speechManager.transcript.isEmpty || isSynthesisActive)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }

    private func toggleRecording() {
        if speechManager.isRecording {
            speechManager.stopRecording()
        } else {
            speechManager.errorMessage = nil
            Task {
                let authorized = await speechManager.requestAuthorization()
                if authorized {
                    speechManager.startRecording()
                } else {
                    sessionError = sessionErrorFromSpeechError()
                }
            }
        }
    }

    private func synthesize() async {
        guard !speechManager.transcript.isEmpty else { return }
        isSynthesisActive = true
        // Placeholder: actual synthesis + navigation will be wired through a coordinator / parent.
        await Task.sleep(NSEC_PER_SEC / 2)
        isSynthesisActive = false
        sessionError = .synthesisNoInternet
    }
}

#Preview("Normal") {
    NavigationStack {
        IdeaSessionView()
    }
}

#Preview("Mic Denied") {
    NavigationStack {
        EurekaOrbErrorView(
            message: "Microphone access is required.\nGo to Settings > Privacy > Microphone to enable it.",
            primaryTitle: "Open Settings",
            primaryAction: {},
            secondaryTitle: "Retry",
            secondaryAction: {}
        )
    }
}

#Preview("No Audio") {
    NavigationStack {
        EurekaOrbErrorView(
            message: "We couldn't detect any audio.\nMake sure your mic isn't blocked and try again.",
            primaryTitle: "Retry",
            primaryAction: {},
            secondaryTitle: "Cancel",
            secondaryAction: {}
        )
    }
}

#Preview("Speech Unavailable") {
    NavigationStack {
        EurekaOrbErrorView(
            message: "Speech recognition isn't available on this device.\nTry a different device or check that your language is supported.",
            primaryTitle: "Retry",
            primaryAction: {},
            secondaryTitle: "Cancel",
            secondaryAction: {}
        )
    }
}

#Preview("Recording Interrupted") {
    NavigationStack {
        EurekaOrbErrorView(
            message: "Recording was interrupted.\nYour audio has been auto-saved.",
            primaryTitle: "Resume",
            primaryAction: {},
            secondaryTitle: "Discard",
            secondaryAction: {}
        )
    }
}

#Preview("Synthesis No Internet") {
    NavigationStack {
        EurekaOrbErrorView(
            message: "No internet connection. Your recording is saved.\nReconnect and tap Retry to generate your summary.",
            primaryTitle: "Retry",
            primaryAction: {},
            secondaryTitle: "Save Raw Notes",
            secondaryAction: {}
        )
    }
}
