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
                    .font(.title2)
                    .bold()

                Text(currentProject.recommendedNextMove ?? "Define your first step")
                    .font(.title3)
                    .fontWeight(.medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color.accentColor.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                Text("Focus on this one action. When you're done, come back and pick the next step from your game plan.")
                    .font(.body)
                    .foregroundStyle(.secondary)

                if let steps = currentProject.gamePlanSteps, !steps.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Up next")
                            .font(.headline)
                        ForEach(Array(steps.dropFirst().prefix(3).enumerated()), id: \.offset) { _, step in
                            HStack(spacing: 8) {
                                Image(systemName: "circle")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(step)
                                    .font(.body)
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Start now")
        .navigationBarTitleDisplayMode(.inline)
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
