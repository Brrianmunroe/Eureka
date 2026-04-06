import SwiftUI
import UIKit

struct IdeaDetailView: View {
    @EnvironmentObject private var ideaStore: IdeaStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var libraryTranscriptExpanded = false
    let project: IdeaProject
    var cameFromSynthesis: Bool = false
    var onViewLibrary: (() -> Void)? = nil
    var onBackToDrawer: (() -> Void)? = nil
    var onAddToDrawer: (() -> Void)? = nil
    /// Draft idea from synthesis overlay: dismiss without saving to the library.
    var onDiscardUnsavedDetail: (() -> Void)? = nil
    /// Shell `GeometryReader` safe area when embedded in a full-screen overlay that uses `ignoresSafeArea` (merges with local geometry so top/bottom chrome stay correct).
    var shellSafeAreaInsets: EdgeInsets = EdgeInsets()

    // MARK: - Synthesis draft typewriter (overlay only)

    @State private var synthesisDraftRevealComplete = false
    @State private var synthesisTypewriterTask: Task<Void, Never>?
    @State private var twTitle = ""
    @State private var twSummaryHeader = ""
    @State private var twSummaryBody = ""
    @State private var twGamePlanHeader = ""
    @State private var twGamePlanBody = ""
    @State private var twNextHeader = ""
    @State private var twNextLine1 = ""
    @State private var twNextLine2 = ""
    @State private var twTranscriptLabel = ""
    @State private var synthesisTranscriptExpanded = false

    /// Always show the latest project from the store (e.g. after GuidedPrompts updates it).
    private var currentProject: IdeaProject {
        ideaStore.projects.first { $0.id == project.id } ?? project
    }

    private var isLibraryShell: Bool {
        onBackToDrawer != nil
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
    }

    /// Library path from `HomeView` shell: same top chrome rhythm as `DrawerView.drawerHeader` (safe area + `vertical` sm only).
    private var libraryDetailInShellBody: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                EurekaIconButton(
                    icon: .arrowLeft,
                    accessibilityLabel: "Back",
                    iconFrameAlignment: .leading,
                    action: performBackToDrawer
                )

                Spacer(minLength: 0)

                Text("Idea")
                    .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)

                Spacer(minLength: 0)

                Color.clear
                    .frame(width: EurekaSpacing.xxl, height: EurekaSpacing.xxl)
            }
            .padding(.horizontal, EurekaSpacing.md)
            .padding(.vertical, EurekaSpacing.sm)
            .background(EurekaSemanticColor.background)

            ScrollView {
                ideaScrollContent
            }
            .scrollIndicators(.visible)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(EurekaSemanticColor.background)
        .toolbar(.hidden, for: .navigationBar)
    }

    /// Synthesis draft (overlay): safe-area insets so scroll content never sits under the bottom fade or status bar.
    @ViewBuilder
    private var standardDetailBody: some View {
        if onAddToDrawer != nil {
            addToIdeasDraftDetailBody
        } else {
            ScrollView {
                ideaScrollContent
            }
            .scrollIndicators(.visible)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(EurekaSemanticColor.background)
            .navigationTitle("Idea")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(onBackToDrawer != nil)
            .toolbar {
                if let onBackToDrawer {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: onBackToDrawer) {
                            Label {
                                Text("Back")
                            } icon: {
                                EurekaCatalogIconImage(
                                    assetName: EurekaMdToolbarIconKind.arrowLeft.assetName(state: .default),
                                    length: EurekaSize.iconLg
                                )
                            }
                        }
                        .accessibilityLabel("Back")
                    }
                } else if cameFromSynthesis, let onViewLibrary {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Ideas", action: onViewLibrary)
                    }
                }
            }
        }
    }

    /// Full-screen synthesis draft: one continuous layout — Cancel + scroll + sticky **Add to Ideas** with **neutral100** fade (scroll hint). Typewriter updates text in place (~1.5s budget); no second “page” swap.
    private var addToIdeasDraftDetailBody: some View {
        GeometryReader { geo in
            let topPad = max(geo.safeAreaInsets.top, shellSafeAreaInsets.top) + EurekaSpacing.screenHeaderTopInset
            let bottomSafe = max(geo.safeAreaInsets.bottom, shellSafeAreaInsets.bottom)
            let footerStackHeight = EurekaSpacing.xxl + Self.synthesisDraftFooterFadeHeight + bottomSafe + EurekaSpacing.synthesisResultBottom
            let scrollBottomPad = footerStackHeight + EurekaSpacing.lg

            ZStack(alignment: .bottom) {
                ScrollView {
                    synthesisDraftScrollColumn
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, scrollBottomPad)
                }
                .scrollIndicators(.visible)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                synthesisDraftStickyFooter(bottomSafe: bottomSafe)
            }
            .padding(.horizontal, EurekaSpacing.md)
            .padding(.top, topPad)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(EurekaSemanticColor.background)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            synthesisTranscriptExpanded = false
            scheduleSynthesisDraftRevealIfNeeded()
        }
        .onDisappear {
            synthesisTypewriterTask?.cancel()
            synthesisTypewriterTask = nil
            synthesisTranscriptExpanded = false
        }
    }

    @ViewBuilder
    private var synthesisDraftScrollColumn: some View {
        let tp = isTypewriterPhase

        VStack(alignment: .leading, spacing: EurekaSpacing.lg) {
            if let dismissDraft = onDiscardUnsavedDetail {
                EurekaCancelIconButton(
                    accessibilityLabel: "Cancel and discard idea",
                    iconFrameAlignment: .leading,
                    action: dismissDraft
                )
            }

            let titleText = tp ? twTitle : currentProject.title
            Text(titleText.isEmpty ? "\u{00a0}" : titleText)
                .eurekaText(EurekaTypography.header01, color: EurekaSemanticColor.textPrimary)

            let summaryHeader = tp ? twSummaryHeader : "Summary"
            let summaryBody = tp ? twSummaryBody : Self.summaryDisplayString(for: currentProject)
            if !summaryHeader.isEmpty || !summaryBody.isEmpty {
                VStack(alignment: .leading, spacing: EurekaSpacing.sm) {
                    if !summaryHeader.isEmpty {
                        Text(summaryHeader)
                            .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)
                    }
                    if !summaryBody.isEmpty {
                        Text(summaryBody)
                            .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textPrimary)
                    }
                }
            }

            let hasSteps = currentProject.gamePlanSteps?.isEmpty == false
            let gpHeader = tp ? twGamePlanHeader : (hasSteps ? "Game plan" : "")
            let gpBody = tp ? twGamePlanBody : (hasSteps ? Self.gamePlanJoined(steps: currentProject.gamePlanSteps!) : "")
            if !gpHeader.isEmpty || !gpBody.isEmpty {
                VStack(alignment: .leading, spacing: EurekaSpacing.sm) {
                    if !gpHeader.isEmpty {
                        Text(gpHeader)
                            .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)
                    }
                    if !gpBody.isEmpty {
                        Text(gpBody)
                            .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textPrimary)
                    }
                }
            }

            let nextLines = Self.nextMoveLines(for: currentProject)
            let nmHeader = tp ? twNextHeader : "Next move"
            let nmLine1 = tp ? twNextLine1 : nextLines.line1
            let nmLine2 = tp ? twNextLine2 : nextLines.line2
            if !nmHeader.isEmpty || !nmLine1.isEmpty || !nmLine2.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    if !nmHeader.isEmpty {
                        Text(nmHeader)
                            .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)
                    }
                    if !nmLine1.isEmpty || !nmLine2.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            if !nmLine1.isEmpty {
                                Text(nmLine1)
                                    .eurekaText(EurekaTypography.bodySemibold, color: EurekaSemanticColor.textPrimary)
                            }
                            if !nmLine2.isEmpty {
                                Text(nmLine2)
                                    .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textSecondary)
                            }
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EurekaSemanticColor.surface)
                        .clipShape(RoundedRectangle(cornerRadius: EurekaRadius.md))
                    }
                }
            }

            if !tp || !twTranscriptLabel.isEmpty {
                synthesisTranscriptDisclosure
            }
        }
    }

    /// Fade band above the primary pill so scroll content composites through transparent pixels (no full-bleed neutral100 behind the gradient).
    private static let synthesisDraftFooterFadeHeight: CGFloat = 56

    @ViewBuilder
    private func synthesisDraftStickyFooter(bottomSafe: CGFloat) -> some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [
                    EurekaColor.neutral100.opacity(0),
                    EurekaColor.neutral100
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: Self.synthesisDraftFooterFadeHeight)
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                EurekaButton(
                    title: "Add to Ideas",
                    style: .primary,
                    action: performAddToDrawer
                )
                .padding(.bottom, bottomSafe + EurekaSpacing.synthesisResultBottom)
            }
            .frame(maxWidth: .infinity)
            .background(EurekaColor.neutral100)
        }
        .frame(maxWidth: .infinity)
    }

    private func scheduleSynthesisDraftRevealIfNeeded() {
        synthesisTypewriterTask?.cancel()
        synthesisTypewriterTask = nil
        resetTypewriterStrings()
        guard onAddToDrawer != nil else {
            synthesisDraftRevealComplete = true
            return
        }
        if reduceMotion {
            synthesisDraftRevealComplete = true
            return
        }
        synthesisDraftRevealComplete = false
        let project = currentProject
        let motionReduced = reduceMotion
        synthesisTypewriterTask = Task { @MainActor in
            await runSynthesisTypewriter(for: project, useHaptics: !motionReduced)
            guard !Task.isCancelled else { return }
            synthesisDraftRevealComplete = true
        }
    }

    private func resetTypewriterStrings() {
        twTitle = ""
        twSummaryHeader = ""
        twSummaryBody = ""
        twGamePlanHeader = ""
        twGamePlanBody = ""
        twNextHeader = ""
        twNextLine1 = ""
        twNextLine2 = ""
        twTranscriptLabel = ""
    }

    /// Target ~1.5s total for all segments (scaled per character).
    private static let typewriterBudgetNanos: UInt64 = 1_500_000_000

    /// UI updates batched this many characters apart to cut SwiftUI invalidations (keeps ~1.5s wall time; sleeps still yield the main actor between steps).
    private static let typewriterUIBatchSize: Int = 3

    /// Ordered segments exactly as typed in ``runSynthesisTypewriter(for:)`` — single source for character totals.
    private static func synthesisTypewriterSegments(for project: IdeaProject) -> [String] {
        var segments: [String] = [
            project.title,
            "Summary",
            summaryDisplayString(for: project)
        ]
        if let steps = project.gamePlanSteps, !steps.isEmpty {
            segments.append("Game plan")
            segments.append(gamePlanJoined(steps: steps))
        }
        let next = nextMoveLines(for: project)
        segments.append(contentsOf: ["Next move", next.line1, next.line2])
        return segments
    }

    private static func synthesisTypewriterTotalCharacters(for project: IdeaProject) -> Int {
        max(synthesisTypewriterSegments(for: project).reduce(0) { $0 + $1.count }, 1)
    }

    @MainActor
    private func typeOutCharacters(
        _ source: String,
        nanosPerChar: UInt64,
        haptics: SynthesisTypewriterHaptics?,
        update: @escaping (String) -> Void
    ) async {
        var acc = ""
        var tick = 0
        let batch = Self.typewriterUIBatchSize
        for ch in source {
            guard !Task.isCancelled else { return }
            acc.append(ch)
            tick += 1
            let flush = tick == source.count || tick % batch == 0
            if flush {
                let snapshot = acc
                let t = tick
                update(snapshot)
                haptics?.impactIfNeeded(tick: t, every: 6)
            }
            try? await Task.sleep(nanoseconds: nanosPerChar)
        }
    }

    @MainActor
    private func runSynthesisTypewriter(for project: IdeaProject, useHaptics: Bool) async {
        let segments = Self.synthesisTypewriterSegments(for: project)
        let totalChars = Self.synthesisTypewriterTotalCharacters(for: project)
        let nanosPerChar = max(1, Self.typewriterBudgetNanos / UInt64(totalChars))
        let haptics = useHaptics ? SynthesisTypewriterHaptics() : nil

        var index = 0
        func typeNext(_ update: @escaping (String) -> Void) async {
            await typeOutCharacters(
                segments[index],
                nanosPerChar: nanosPerChar,
                haptics: haptics,
                update: update
            )
            index += 1
        }

        await typeNext { twTitle = $0 }
        await typeNext { twSummaryHeader = $0 }
        await typeNext { twSummaryBody = $0 }

        if project.gamePlanSteps.map({ !$0.isEmpty }) ?? false {
            await typeNext { twGamePlanHeader = $0 }
            await typeNext { twGamePlanBody = $0 }
        }

        await typeNext { twNextHeader = $0 }
        await typeNext { twNextLine1 = $0 }
        await typeNext { twNextLine2 = $0 }
        twTranscriptLabel = "Transcript"
    }

    private static func summaryDisplayString(for project: IdeaProject) -> String {
        if let bullets = project.summaryBullets, !bullets.isEmpty {
            return bullets.joined(separator: "\n")
        }
        return project.summary
    }

    private static func gamePlanJoined(steps: [String]) -> String {
        steps.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
    }

    private static func nextMoveLines(for project: IdeaProject) -> (line1: String, line2: String) {
        if let scheduled = project.scheduledPlan {
            return (scheduled, "Your committed plan")
        }
        let move = project.recommendedNextMove ?? "Define your first step"
        let reason = project.nextMoveReason ?? "Starting with one clear action reduces activation energy."
        return (move, reason)
    }

    private var isSynthesisDraftOverlay: Bool {
        onAddToDrawer != nil
    }

    /// True while the typewriter is actively building up text character-by-character (draft overlay only).
    private var isTypewriterPhase: Bool {
        isSynthesisDraftOverlay && !reduceMotion && !synthesisDraftRevealComplete
    }

    /// Collapsible raw transcript; Raleway body for label and expanded copy (product spec — not on base Figma frame).
    private var synthesisTranscriptDisclosure: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    synthesisTranscriptExpanded.toggle()
                }
            } label: {
                HStack(spacing: EurekaSpacing.sm) {
                    Text("Transcript")
                        .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)
                    Spacer(minLength: 0)
                    LibraryTranscriptChevron(expanded: synthesisTranscriptExpanded)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(EurekaPressForwardingButtonStyle())

            if synthesisTranscriptExpanded {
                Text(currentProject.rawTranscript)
                    .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, EurekaSpacing.sm)
            }
        }
    }

    @ViewBuilder
    private var ideaScrollContent: some View {
        if isLibraryShell {
            libraryIdeaScrollContent
        } else {
            standardIdeaScrollContent
        }
    }

    private var libraryIdeaScrollContent: some View {
        VStack(alignment: .leading, spacing: EurekaSpacing.lg) {
            Text(currentProject.title)
                .eurekaText(EurekaTypography.header01, color: EurekaSemanticColor.textPrimary)

            summarySection
            gamePlanSection
            nextMoveCard
            libraryTranscriptExpander

            Text("Last updated \(currentProject.lastUpdated.formatted(date: .abbreviated, time: .shortened))")
                .eurekaText(EurekaTypography.label, color: EurekaSemanticColor.textSecondary)

            moreActionsSection
        }
        .padding(.horizontal, EurekaSpacing.md)
        .padding(.bottom, EurekaSpacing.lg)
    }

    private var standardIdeaScrollContent: some View {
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
        VStack(alignment: .leading, spacing: isLibraryShell ? EurekaSpacing.md : EurekaSpacing.sm) {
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
            VStack(alignment: .leading, spacing: isLibraryShell ? 10 : EurekaSpacing.sm) {
                Text("Game plan")
                    .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(index + 1).")
                                .eurekaText(EurekaTypography.body, color: isSynthesisDraftOverlay ? EurekaSemanticColor.textPrimary : EurekaSemanticColor.textSecondary)
                            Text(step)
                                .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textPrimary)
                        }
                        .padding(.leading, isSynthesisDraftOverlay ? 24 : 0)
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
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(EurekaSemanticColor.surface)
            .clipShape(RoundedRectangle(cornerRadius: EurekaRadius.md))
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

    /// Library shell: transcript row uses chevron-down for disclosure only (not a navigation arrow).
    private var libraryTranscriptExpander: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    libraryTranscriptExpanded.toggle()
                }
            } label: {
                HStack(spacing: EurekaSpacing.sm) {
                    Text("Transcript")
                        .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)
                    Spacer(minLength: 0)
                    LibraryTranscriptChevron(expanded: libraryTranscriptExpanded)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(EurekaPressForwardingButtonStyle())

            if libraryTranscriptExpanded {
                Text(currentProject.rawTranscript)
                    .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, EurekaSpacing.sm)
            }
        }
    }

    @ViewBuilder
    private var moreActionsSection: some View {
        // Guided Prompts and Continue by voice are Out for V1.
        // Section hidden until those features are in scope.
        EmptyView()
    }

}

/// One generator for the whole synthesis typewriter so haptics stay crisp under load (`prepare` before each pulse).
@MainActor
private final class SynthesisTypewriterHaptics {
    private let generator = UIImpactFeedbackGenerator(style: .light)

    func impactIfNeeded(tick: Int, every: Int) {
        guard tick > 0, tick % every == 0 else { return }
        generator.prepare()
        generator.impactOccurred(intensity: 0.38)
    }
}

/// SF chevron for library transcript row; tint follows ``EurekaPressForwardingButtonStyle``.
private struct LibraryTranscriptChevron: View {
    @Environment(\.eurekaToolbarButtonPressed) private var pressed
    var expanded: Bool

    var body: some View {
        EurekaSFToolbarSymbolImage(systemName: "chevron.down")
            .foregroundStyle(pressed ? EurekaColor.neutral400 : EurekaSemanticColor.textPrimary)
            .rotationEffect(.degrees(expanded ? 0 : -90))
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
