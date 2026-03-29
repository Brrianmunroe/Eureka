import SwiftUI

struct IdeaDetailView: View {
    @EnvironmentObject private var ideaStore: IdeaStore
    let project: IdeaProject
    var cameFromSynthesis: Bool = false
    var onViewLibrary: (() -> Void)? = nil
    var onBackToDrawer: (() -> Void)? = nil
    var onAddToDrawer: (() -> Void)? = nil

    @State private var showScheduleSheet = false

    /// Always show the latest project from the store (e.g. after GuidedPrompts updates it).
    private var currentProject: IdeaProject {
        ideaStore.projects.first { $0.id == project.id } ?? project
    }

    private func performBackToDrawer() {
        onBackToDrawer?()
    }

    private func performAddToDrawer() {
        onAddToDrawer?()
    }

    var body: some View {
        Group {
            if onBackToDrawer != nil {
                libraryDetailInShellBody
            } else {
                standardDetailBody
            }
        }
        .sheet(isPresented: $showScheduleSheet) {
            ScheduleView(
                project: currentProject,
                onSave: {
                    showScheduleSheet = false
                }
            )
            .environmentObject(ideaStore)
        }
    }

    /// Library path from `HomeView` shell: edge swipe is on `HomeView` (same strips as drawer); no `ScrollView` under the gesture.
    private var libraryDetailInShellBody: some View {
        GeometryReader { geo in
            let topInset = geo.safeAreaInsets.top
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Button(action: performBackToDrawer) {
                        Image(systemName: "chevron.left")
                            .font(.body.weight(.semibold))
                    }
                    .accessibilityLabel("Back")

                    Spacer(minLength: 0)

                    Text("Idea")
                        .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)

                    Spacer(minLength: 0)

                    Color.clear
                        .frame(width: 44, height: 44)
                }
                .padding(.horizontal, 8)
                .padding(.top, topInset > 0 ? topInset : 8)
                .padding(.bottom, 10)
                .background(Color(uiColor: .systemBackground))

                ScrollView {
                    ideaScrollContent
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .background(Color(uiColor: .systemBackground))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbar(.hidden, for: .navigationBar)
    }

    /// Synthesis, `IdeaLibraryView`, previews: system navigation bar.
    private var standardDetailBody: some View {
        ZStack(alignment: .bottom) {
            GeometryReader { geo in
                ScrollView {
                    ideaScrollContent
                        .padding(.bottom, onAddToDrawer != nil ? 130 : 0)
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }

            if onAddToDrawer != nil {
                bottomAddBar
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Idea")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(onBackToDrawer != nil || onAddToDrawer != nil)
        .toolbar {
            if let onBackToDrawer, onAddToDrawer == nil {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onBackToDrawer) {
                        Label("Back", systemImage: "chevron.left")
                    }
                    .accessibilityLabel("Back")
                }
            } else if cameFromSynthesis, let onViewLibrary, onAddToDrawer == nil {
                ToolbarItem(placement: .primaryAction) {
                    Button("Ideas", action: onViewLibrary)
                }
            }
        }
    }

    private var ideaScrollContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(currentProject.title)
                .eurekaText(EurekaTypography.header01, color: EurekaSemanticColor.textPrimary)

            summarySection
            gamePlanSection
            nextMoveCard
            transcriptAccordion

            Text("Last updated \(currentProject.lastUpdated.formatted(date: .abbreviated, time: .shortened))")
                .eurekaText(EurekaTypography.label, color: EurekaSemanticColor.textSecondary)
                .padding(.top, 8)

            Divider()
                .padding(.vertical, 8)

            moreActionsSection
        }
        .padding()
    }

    @ViewBuilder
    private var summarySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Summary")
                .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)
            if let bullets = currentProject.summaryBullets, !bullets.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(bullets, id: \.self) { bullet in
                        Text(bullet)
                            .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textPrimary)
                    }
                }
            } else {
                Text(currentProject.summary)
                    .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textPrimary)
            }
        }
    }

    @ViewBuilder
    private var gamePlanSection: some View {
        if let steps = currentProject.gamePlanSteps, !steps.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Game plan")
                    .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(index + 1).")
                                .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textSecondary)
                            Text(step)
                                .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textPrimary)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var nextMoveCard: some View {
        let nextMove = currentProject.recommendedNextMove ?? "Define your first step"
        let reason = currentProject.nextMoveReason ?? "Starting with one clear action reduces activation energy."

        VStack(alignment: .leading, spacing: 12) {
            Text("Next move")
                .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)

            VStack(alignment: .leading, spacing: 12) {
                if let scheduled = currentProject.scheduledPlan {
                    Text(scheduled)
                        .eurekaText(EurekaTypography.bodySemibold, color: EurekaSemanticColor.textPrimary)
                    Text("Your committed plan")
                        .eurekaText(EurekaTypography.label, color: EurekaSemanticColor.textSecondary)
                } else {
                    Text(nextMove)
                        .eurekaText(EurekaTypography.bodySemibold, color: EurekaSemanticColor.textPrimary)
                    Text(reason)
                        .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textSecondary)
                }

                HStack(spacing: 12) {
                    NavigationLink {
                        StartExecutionView(project: currentProject)
                            .environmentObject(ideaStore)
                    } label: {
                        Text("Start now")
                            .eurekaText(EurekaTypography.bodySemibold, color: EurekaSemanticColor.textInverse)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(Color.accentColor)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(TapGesture().onEnded {
                        ideaStore.updateProjectActionState(currentProject, actionState: .committed)
                    })

                    Button {
                        showScheduleSheet = true
                    } label: {
                        Text("Schedule")
                            .eurekaText(EurekaTypography.bodySemibold, color: EurekaSemanticColor.actionPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(Color.accentColor.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)

                    Button {
                        ideaStore.updateProjectActionState(currentProject, actionState: .saved_for_later)
                    } label: {
                        Text("Save for later")
                            .eurekaText(EurekaTypography.bodySemibold, color: EurekaSemanticColor.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(Color(uiColor: .secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    @ViewBuilder
    private var transcriptAccordion: some View {
        DisclosureGroup("Transcript") {
            Text(currentProject.rawTranscript)
                .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
        }
        .font(EurekaTypography.header02.font)
    }

    @ViewBuilder
    private var moreActionsSection: some View {
        // Guided Prompts and Continue by voice are Out for V1.
        // Section hidden until those features are in scope.
        EmptyView()
    }

    private var bottomAddBar: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [
                    Color.clear,
                    Color(uiColor: .systemBackground).opacity(0.8),
                    Color(uiColor: .systemBackground)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 34)

            Button(action: performAddToDrawer) {
                Text("Add to Ideas")
                    .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textInverse)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Color.accentColor)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 12)
            .background(Color(uiColor: .systemBackground))
        }
    }
}

#Preview {
    let example = IdeaProject(
        title: "Sample Idea",
        summary: "This is a synthesized summary of the idea.",
        rawTranscript: "User spoke about a product that helps people capture and execute on ideas.",
        summaryBullets: ["• First point", "• Second point"],
        gamePlanSteps: ["Step 1", "Step 2", "Step 3"],
        recommendedNextMove: "Write down the first thing you'll do",
        nextMoveReason: "Starting with one clear action reduces activation energy."
    )
    NavigationStack {
        IdeaDetailView(project: example)
            .environmentObject(IdeaStore())
    }
}
