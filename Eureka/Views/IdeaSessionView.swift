import SwiftUI

struct IdeaSessionView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var speechManager = SpeechRecognitionManager()
    @State private var isSynthesisActive = false
    @State private var synthesisError: String?

    private let placeholderText = "Press record and start talking through your idea."
    private let recordButtonHeight: CGFloat = 44

    var body: some View {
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

            if let error = synthesisError {
                Text(error)
                    .eurekaText(EurekaTypography.label, color: EurekaColor.error400)
                    .padding(.horizontal, 24)
            }

            controls
        }
        .navigationBarBackButtonHidden()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
    }

    private var header: some View {
        HStack {
            Button(action: { dismiss() }) {
                Image(systemName: "chevron.backward")
                    .font(.body)
            }
            Spacer()
            Text("New idea")
                .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)
            Spacer()
            Spacer().frame(width: 24)
        }
        .padding()
    }

    private var transcriptSection: some View {
        Group {
            if let error = speechManager.errorMessage {
                Text(error)
                    .foregroundStyle(.red)
            } else {
                Text(speechManager.transcript.isEmpty ? placeholderText : speechManager.transcript)
                    .foregroundStyle(speechManager.transcript.isEmpty ? .secondary : .primary)
            }
        }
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
                }
            }
        }
    }

    private func synthesize() async {
        guard !speechManager.transcript.isEmpty else { return }
        synthesisError = nil
        isSynthesisActive = true
        // Placeholder: actual synthesis + navigation will be wired through a coordinator / parent.
        await Task.sleep(NSEC_PER_SEC / 2)
        isSynthesisActive = false
        synthesisError = "Synthesis is not wired yet – this will navigate to the Synthesis screen."
    }
}

#Preview {
    NavigationStack {
        IdeaSessionView()
    }
}

