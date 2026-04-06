import SwiftUI

struct GuidedPromptsView: View {
    @EnvironmentObject private var ideaStore: IdeaStore
    let project: IdeaProject

    @Environment(\.dismiss) private var dismiss

    @State private var goal: String = ""
    @State private var audience: String = ""
    @State private var steps: String = ""
    @State private var risks: String = ""
    @State private var nextActions: String = ""
    @State private var saveError: String?

    var body: some View {
        Form {
            Section("Goal") {
                TextField("What are you trying to achieve?", text: $goal, axis: .vertical)
            }
            Section("Audience") {
                TextField("Who is this for?", text: $audience, axis: .vertical)
            }
            Section("Execution steps") {
                TextField("What are the major steps?", text: $steps, axis: .vertical)
            }
            Section("Risks") {
                TextField("What could go wrong?", text: $risks, axis: .vertical)
            }
            Section("Next 3 actions") {
                TextField("What can you do in the next 48 hours?", text: $nextActions, axis: .vertical)
            }

            if let saveError {
                Section {
                    Text(saveError)
                        .eurekaText(EurekaTypography.label, color: EurekaColor.error400)
                }
            }

            Section {
                Button("Done") {
                    save()
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(EurekaSemanticColor.background)
        .navigationTitle("Guided prompts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(EurekaSemanticColor.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private func save() {
        // For now we simply append the prompts into the summary; later this can be a richer model.
        var composedSummary = project.summary

        func appendSection(title: String, value: String) {
            guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            composedSummary += "\n\n\(title):\n\(value)"
        }

        appendSection(title: "Goal", value: goal)
        appendSection(title: "Audience", value: audience)
        appendSection(title: "Execution steps", value: steps)
        appendSection(title: "Risks", value: risks)
        appendSection(title: "Next 3 actions", value: nextActions)

        ideaStore.updateProject(project, withUpdatedSummary: composedSummary)
        dismiss()
    }
}

#Preview {
    let example = IdeaProject(
        title: "Sample Idea",
        summary: "This is a synthesized summary of the idea.",
        rawTranscript: "User spoke about a product that helps people capture and execute on ideas."
    )
    NavigationStack {
        GuidedPromptsView(project: example)
            .environmentObject(IdeaStore())
    }
}

