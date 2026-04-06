//
//  ScheduleView.swift
//  Eureka
//

import SwiftUI

struct ScheduleView: View {
    @EnvironmentObject private var ideaStore: IdeaStore
    let project: IdeaProject
    var onSave: () -> Void

    @State private var whenContext: String = ""
    @State private var actionText: String = ""

    @Environment(\.dismiss) private var dismiss

    private var currentProject: IdeaProject {
        ideaStore.projects.first { $0.id == project.id } ?? project
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("When (e.g. Tomorrow at 9am, After my morning coffee)", text: $whenContext, axis: .vertical)
                } header: {
                    Text("When")
                } footer: {
                    Text("Pick a specific time or context that works for you.")
                }

                Section {
                    TextField("I will...", text: $actionText, axis: .vertical)
                } header: {
                    Text("I will")
                } footer: {
                    Text("The action you'll take when the time comes.")
                }

                Section {
                    Button("Save plan") {
                        saveAndDismiss()
                    }
                    .frame(maxWidth: .infinity)
                    .disabled(whenContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || actionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .scrollContentBackground(.hidden)
            .background(EurekaSemanticColor.background)
            .navigationTitle("Schedule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(EurekaSemanticColor.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                if actionText.isEmpty {
                    actionText = currentProject.recommendedNextMove ?? ""
                }
            }
        }
    }

    private func saveAndDismiss() {
        let when = whenContext.trimmingCharacters(in: .whitespacesAndNewlines)
        let action = actionText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !when.isEmpty, !action.isEmpty else { return }
        let plan = "When \(when), I will \(action)."
        ideaStore.updateProjectScheduledPlan(currentProject, scheduledPlan: plan)
        onSave()
        dismiss()
    }
}

#Preview {
    let example = IdeaProject(
        title: "Sample Idea",
        summary: "Summary",
        rawTranscript: "Transcript",
        recommendedNextMove: "Write down the first thing you'll do"
    )
    ScheduleView(project: example, onSave: {})
        .environmentObject(IdeaStore())
}
