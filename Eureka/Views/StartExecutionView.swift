//
//  StartExecutionView.swift
//  Eureka
//

import SwiftUI

struct StartExecutionView: View {
    @EnvironmentObject private var ideaStore: IdeaStore
    let project: IdeaProject

    private var currentProject: IdeaProject {
        ideaStore.projects.first { $0.id == project.id } ?? project
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Your first move")
                    .eurekaText(EurekaTypography.header01, color: EurekaSemanticColor.textPrimary)

                Text(currentProject.recommendedNextMove ?? "Define your first step")
                    .eurekaText(EurekaTypography.bodyLead, color: EurekaSemanticColor.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color.accentColor.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                Text("Focus on this one action. When you're done, come back and pick the next step from your game plan.")
                    .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textSecondary)

                if let steps = currentProject.gamePlanSteps, !steps.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Up next")
                            .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)
                        ForEach(Array(steps.dropFirst().prefix(3).enumerated()), id: \.offset) { _, step in
                            HStack(spacing: 8) {
                                Image(systemName: "circle")
                                    .font(EurekaTypography.label.font)
                                    .foregroundStyle(.secondary)
                                Text(step)
                                    .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textPrimary)
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .background(EurekaSemanticColor.background)
        .navigationTitle("Start now")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(EurekaSemanticColor.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }
}

#Preview {
    let example = IdeaProject(
        title: "Sample Idea",
        summary: "Summary",
        rawTranscript: "Transcript",
        gamePlanSteps: ["Step 1", "Step 2", "Step 3"],
        recommendedNextMove: "Write down the first thing you'll do"
    )
    NavigationStack {
        StartExecutionView(project: example)
            .environmentObject(IdeaStore())
    }
}
