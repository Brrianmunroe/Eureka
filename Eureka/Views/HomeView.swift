//
//  HomeView.swift
//  Eureka
//

import SwiftUI
import UIKit

/// Tracks whether the initial cold-launch shell reset has already been applied
/// for the current app process.
private enum HomeShellLaunch {
    static var didApplyInitialShell = false
}

private enum DrawerEdgeSwipeKind {
    /// Home: left-edge strip, drag right to open the drawer.
    case openFromHome
    /// Drawer: right-edge strip, drag left (toward home) to dismiss.
    case closeToHome
}

struct HomeView: View {
    @EnvironmentObject private var ideaStore: IdeaStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Horizontal offset of the drawer: `0` = fully open, `-width` = fully off-screen (home visible).
    @State private var drawerOffset: CGFloat = -UIScreen.main.bounds.width
    /// Captures `drawerOffset` at gesture start for interactive dragging.
    @State private var drawerDragAnchor: CGFloat?
    /// Latest container width (for callbacks outside `GeometryReader`).
    @State private var layoutWidth: CGFloat = UIScreen.main.bounds.width
    @State private var layoutHeight: CGFloat = UIScreen.main.bounds.height
    @State private var showInterruptedAlert = false
    @State private var cameFromSynthesisForDetail = true
    @State private var isProcessingTap = false
    @State private var isSynthesizing = false
    /// Invalidates in-flight synthesis when shell resets or a new slide commit starts.
    @State private var synthesisSessionID = UUID()
    @State private var synthesisExpandActive = false
    @State private var synthesisExpandFromFrame: CGRect = .zero
    @State private var synthesisExpandProgress: CGFloat = 0
    @State private var synthesisExpandContentOpacity: CGFloat = 1
    @State private var synthesisError: String?
    @State private var synthesizedProject: IdeaProject?
    @State private var navigateToDetail = false
    /// Library idea shown above the drawer in the shell `ZStack` (not `NavigationStack`) so swipe reveals the real drawer.
    @State private var libraryOverlayProject: IdeaProject?
    /// Horizontal offset of the library detail overlay: `0` = full width on screen, `W` = off to the right.
    @State private var libraryDetailSlide: CGFloat = 0
    /// Same role as `drawerDragAnchor` — gesture must live on shell overlays, not inside `ScrollView`.
    @State private var libraryDetailDragAnchor: CGFloat?
    /// Once true, the finger started a horizontal back-swipe; we keep tracking width even if the stroke ends diagonal (avoids double-swipe).
    @State private var libraryEdgeGestureLockedHorizontal = false
    @State private var libraryOverlayDismissTask: Task<Void, Never>?
    @State private var backDropTask: Task<Void, Never>?
    @State private var draftPersistenceTask: Task<Void, Never>?
    @State private var topDrawerRowFrame: CGRect?
    @State private var backDropProject: IdeaProject?
    @State private var backDropFromFrame: CGRect = .zero
    @State private var backDropToFrame: CGRect = .zero
    @State private var backDropProgress: CGFloat = 0
    @State private var backDropInFlight = false
    @State private var preparingIncomingInsert = false
    @State private var drawerArrivalHighlightID: UUID?
    @StateObject private var speechManager = SpeechRecognitionManager()
    @State private var dismissedSpeechRecognitionUnavailable = false

    /// Dismisses library overlay (shell); drawer stays open (`drawerOffset` unchanged).
    private var dismissLibraryOverlay: () -> Void {
        {
            libraryOverlayDismissTask?.cancel()
            libraryOverlayDismissTask = nil
            libraryOverlayProject = nil
            libraryDetailSlide = 0
        }
    }

    private func addDraftProjectToDrawer(_ project: IdeaProject) {
        if !ideaStore.projects.contains(where: { $0.id == project.id }) {
            ideaStore.insertProjectAtTop(project)
        }
        navigateToDetail = false
        withAnimation(StandardEdgeSwipe.snapAnimation) {
            drawerOffset = 0
            libraryDetailSlide = 0
        }
    }

    private func fallbackTopRowFrame(width W: CGFloat) -> CGRect {
        CGRect(
            x: 16,
            y: 124,
            width: max(220, W - 32),
            height: 78
        )
    }

    /// Resets only shell/navigation state so a fresh launch lands on Home.
    /// Draft transcript state is intentionally preserved.
    private func resetToHomeShell(width W: CGFloat) {
        synthesizedProject = nil
        navigateToDetail = false
        cameFromSynthesisForDetail = true
        libraryOverlayDismissTask?.cancel()
        libraryOverlayDismissTask = nil
        libraryOverlayProject = nil
        libraryDetailSlide = 0
        libraryDetailDragAnchor = nil
        libraryEdgeGestureLockedHorizontal = false
        backDropTask?.cancel()
        backDropTask = nil
        backDropProject = nil
        backDropProgress = 0
        backDropInFlight = false
        preparingIncomingInsert = false
        drawerArrivalHighlightID = nil
        drawerDragAnchor = nil
        drawerOffset = -W
        synthesisSessionID = UUID()
        synthesisExpandActive = false
        synthesisExpandProgress = 0
        synthesisExpandContentOpacity = 1
        synthesisExpandFromFrame = .zero
        isSynthesizing = false
    }

    /// Applies the one-time cold-launch shell reset only after layout width is valid.
    private func applyInitialHomeShellIfNeeded(width W: CGFloat) {
        guard !HomeShellLaunch.didApplyInitialShell else { return }
        guard W > 1 else { return }
        HomeShellLaunch.didApplyInitialShell = true
        resetToHomeShell(width: W)
    }

    var body: some View {
        GeometryReader { geometry in
            let W = geometry.size.width
            let dimProgress = max(0, min(1, (drawerOffset + W) / max(W, 1)))

            ZStack(alignment: .leading) {
                mainContent

                Color.black.opacity(0.3 * dimProgress)
                    .ignoresSafeArea()
                    .allowsHitTesting(dimProgress > 0.05)
                    .onTapGesture {
                        withAnimation(StandardEdgeSwipe.snapAnimation) {
                            drawerOffset = -W
                        }
                    }
                    .zIndex(0.5)

                DrawerView(
                    onClose: {
                        withAnimation(StandardEdgeSwipe.snapAnimation) {
                            drawerOffset = -layoutWidth
                        }
                    },
                    onSelectIdea: { project in
                        cameFromSynthesisForDetail = false
                        libraryDetailSlide = 0
                        libraryOverlayProject = project
                    }
                )
                .environmentObject(ideaStore)
                .frame(width: W)
                .offset(x: drawerOffset)
                .zIndex(1)

                if let project = libraryOverlayProject {
                    IdeaDetailView(
                        project: project,
                        cameFromSynthesis: false,
                        onViewLibrary: nil,
                        onBackToDrawer: dismissLibraryOverlay,
                        onAddToDrawer: nil
                    )
                    .environmentObject(ideaStore)
                    .frame(width: W, height: geometry.size.height)
                    .offset(x: libraryDetailSlide)
                    .zIndex(2)
                }

            }
            // Edge gestures must stay on **fixed** screen space. Open was on `mainContent` (ok); close was on
            // the sliding `DrawerView`, so drag math used a moving frame and felt tighter than opening.
            .overlay(alignment: .leading) {
                if libraryOverlayProject != nil {
                    libraryDetailEdgeSwipeStrip(width: W)
                } else if drawerOffset < 0 {
                    drawerEdgeSwipeStrip(kind: .openFromHome, width: W)
                }
            }
            .overlay(alignment: .trailing) {
                if drawerOffset > -W + 1, libraryOverlayProject == nil {
                    drawerEdgeSwipeStrip(kind: .closeToHome, width: W)
                }
            }
            .overlay {
                if synthesisExpandActive {
                    GeometryReader { geo in
                        synthesisExpandChrome(fullGlobal: geo.frame(in: .global))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea(.all)
                }
            }
            .onAppear {
                layoutWidth = W
                layoutHeight = geometry.size.height
                applyInitialHomeShellIfNeeded(width: W)
                drawerOffset = min(0, max(-W, drawerOffset))
            }
            .onChange(of: W) { _, newW in
                layoutWidth = newW
                applyInitialHomeShellIfNeeded(width: newW)
                drawerOffset = min(0, max(-newW, drawerOffset))
                libraryDetailSlide = min(newW, max(0, libraryDetailSlide))
            }
            .onChange(of: geometry.size.height) { _, newH in
                layoutHeight = newH
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(edges: .bottom)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                flushDraftToDisk()
                if speechManager.isRecording {
                    speechManager.stopRecording()
                    showInterruptedAlert = true
                }
            }
        }
        .onChange(of: speechManager.transcript) { _, newValue in
            scheduleDraftPersist(newValue)
        }
        .task {
            restoreDraftIfAvailable()
        }
        .onDisappear {
            backDropTask?.cancel()
            backDropTask = nil
            preparingIncomingInsert = false
        }
        .alert("Recording Interrupted", isPresented: $showInterruptedAlert) {
            Button("Resume") {
                showInterruptedAlert = false
            }
            Button("Discard", role: .destructive) {
                discardTranscriptDraft()
                showInterruptedAlert = false
            }
        } message: {
            Text("Recording was interrupted. Your audio has been auto-saved.")
        }
        .background(
            Group {
                NavigationLink(
                    destination: Group {
                        if let project = synthesizedProject, cameFromSynthesisForDetail {
                            IdeaDetailView(
                                project: project,
                                cameFromSynthesis: true,
                                onViewLibrary: nil,
                                onBackToDrawer: nil,
                                onAddToDrawer: { addDraftProjectToDrawer(project) }
                            )
                            .environmentObject(ideaStore)
                        }
                    }
                    .onDisappear {
                        navigateToDetail = false
                        libraryDetailSlide = 0
                        synthesizedProject = nil
                    },
                    isActive: $navigateToDetail
                ) {
                    EmptyView()
                }
                .hidden()
            }
        )
    }

    /// Edge strips so drags don’t fight list swipe-to-delete (row swipes start away from these bezels).
    private func drawerEdgeSwipeStrip(kind: DrawerEdgeSwipeKind, width W: CGFloat) -> some View {
        let safeEdges: Edge.Set = kind == .openFromHome ? [.vertical, .leading] : [.vertical, .trailing]
        return Color.clear
            .frame(width: StandardEdgeSwipe.Metrics.edgeWidth)
            .frame(maxHeight: .infinity)
            .ignoresSafeArea(edges: safeEdges)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if drawerDragAnchor == nil { drawerDragAnchor = drawerOffset }
                        guard let base = drawerDragAnchor else { return }
                        let t = value.translation
                        if abs(t.width) < StandardEdgeSwipe.Metrics.dragDeadzone,
                           abs(t.height) < StandardEdgeSwipe.Metrics.dragDeadzone { return }
                        guard abs(t.width) >= abs(t.height) else { return }
                        let proposed = base + t.width
                        // 1:1 tracking while dragging — no extra “stickiness” vs. opening.
                        drawerOffset = min(0, max(-W, proposed))
                    }
                    .onEnded { value in
                        defer { drawerDragAnchor = nil }
                        if abs(value.translation.width) < abs(value.translation.height) {
                            settleDrawerWithoutVelocity(width: W)
                            return
                        }
                        finishDrawerSnap(width: W, gesture: value)
                    }
            )
    }

    private func finishDrawerSnap(width W: CGFloat, gesture: DragGesture.Value) {
        let target = StandardEdgeSwipe.snapDrawerTarget(
            width: W,
            translation: gesture.translation.width,
            currentOffset: drawerOffset,
            gesture: gesture
        )
        withAnimation(StandardEdgeSwipe.snapAnimation) {
            drawerOffset = target
        }
        StandardEdgeSwipe.playCommitHaptic()
    }

    private func settleDrawerWithoutVelocity(width W: CGFloat) {
        let target = StandardEdgeSwipe.nearestDrawerEndpoint(width: W, currentOffset: drawerOffset)
        withAnimation(StandardEdgeSwipe.snapAnimation) {
            drawerOffset = target
        }
    }

    // MARK: - Library idea overlay edge (same strip geometry + gesture as `drawerEdgeSwipeStrip`)

    private func libraryDetailEdgeSwipeStrip(width W: CGFloat) -> some View {
        Color.clear
            .frame(width: StandardEdgeSwipe.Metrics.edgeWidth)
            .frame(maxHeight: .infinity)
            .ignoresSafeArea(edges: [.vertical, .leading])
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if libraryDetailDragAnchor == nil {
                            libraryDetailDragAnchor = libraryDetailSlide
                            libraryEdgeGestureLockedHorizontal = false
                        }
                        guard let base = libraryDetailDragAnchor else { return }
                        let t = value.translation
                        if abs(t.width) < StandardEdgeSwipe.Metrics.dragDeadzone,
                           abs(t.height) < StandardEdgeSwipe.Metrics.dragDeadzone { return }
                        if abs(t.width) >= abs(t.height) {
                            libraryEdgeGestureLockedHorizontal = true
                        }
                        guard libraryEdgeGestureLockedHorizontal else { return }
                        let proposed = base + t.width
                        libraryDetailSlide = min(W, max(0, proposed))
                    }
                    .onEnded { value in
                        let hadHorizontalBackIntent = libraryEdgeGestureLockedHorizontal
                            || libraryDetailSlide > StandardEdgeSwipe.Metrics.tinyTranslation
                        defer {
                            libraryDetailDragAnchor = nil
                            libraryEdgeGestureLockedHorizontal = false
                        }
                        libraryOverlayDismissTask?.cancel()
                        let verticalDominant = abs(value.translation.width) < abs(value.translation.height)
                        if !hadHorizontalBackIntent && verticalDominant {
                            settleLibraryDetailWithoutVelocity(width: W)
                        } else {
                            finishLibraryDetailSnap(width: W, gesture: value)
                        }
                    }
            )
    }

    private func finishLibraryDetailSnap(width W: CGFloat, gesture: DragGesture.Value) {
        let target = StandardEdgeSwipe.snapOverlaySlideLikeDrawer(
            width: W,
            translation: gesture.translation.width,
            currentSlide: libraryDetailSlide,
            gesture: gesture
        )
        withAnimation(StandardEdgeSwipe.snapAnimation) {
            libraryDetailSlide = target
        }
        StandardEdgeSwipe.playCommitHaptic()
        if target >= W - 0.5 {
            libraryOverlayDismissTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                dismissLibraryOverlay()
            }
        }
    }

    private func settleLibraryDetailWithoutVelocity(width W: CGFloat) {
        let nearest = StandardEdgeSwipe.nearestOverlaySlideEndpointLikeDrawer(width: W, currentSlide: libraryDetailSlide)
        withAnimation(StandardEdgeSwipe.snapAnimation) {
            libraryDetailSlide = nearest
        }
        if nearest >= W - 0.5 {
            libraryOverlayDismissTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                dismissLibraryOverlay()
            }
        }
    }

    private func backDropLayer(project: IdeaProject) -> some View {
        let clamped = min(1, max(0, backDropProgress))
        let x = backDropFromFrame.minX + (backDropToFrame.minX - backDropFromFrame.minX) * clamped
        let y = backDropFromFrame.minY + (backDropToFrame.minY - backDropFromFrame.minY) * clamped
        let width = backDropFromFrame.width + (backDropToFrame.width - backDropFromFrame.width) * clamped
        let height = backDropFromFrame.height + (backDropToFrame.height - backDropFromFrame.height) * clamped
        let corner = 20 + (12 - 20) * clamped

        return VStack(alignment: .leading, spacing: 6) {
            Text(project.title)
                .eurekaText(clamped > 0.55 ? EurekaTypography.header02 : EurekaTypography.header03, color: EurekaSemanticColor.textPrimary)
                .lineLimit(2)
            Text(project.summary)
                .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textSecondary)
                .lineLimit(clamped > 0.55 ? 2 : 8)
        }
        .padding(14)
        .frame(width: width, height: max(56, height), alignment: .topLeading)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: corner))
        .overlay(
            RoundedRectangle(cornerRadius: corner)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.08), radius: 12, x: 0, y: 7)
        .position(x: x + width / 2, y: y + max(56, height) / 2)
        .opacity(reduceMotion ? (1 - clamped) : 1)
    }

    private static let synthesisExpandAnimationDuration: TimeInterval = 0.45

    /// Full-screen shell: white thumb lerps to `fullGlobal` (like `backDropLayer`), then loading placeholder until synthesis finishes.
    private func synthesisExpandChrome(fullGlobal: CGRect) -> some View {
        let fromRaw = synthesisExpandFromFrame
        let from: CGRect = (fromRaw.width > 1 && fromRaw.height > 1) ? fromRaw : Self.fallbackSynthesisThumbGlobalFrame()
        let p = min(1, max(0, synthesisExpandProgress))
        let x = from.minX + (fullGlobal.minX - from.minX) * p
        let y = from.minY + (fullGlobal.minY - from.minY) * p
        let w = from.width + (fullGlobal.width - from.width) * p
        let h = from.height + (fullGlobal.height - from.height) * p
        let startCorner = min(from.width, from.height) / 2
        let corner = startCorner * (1 - p)
        let loadingReveal = Double(min(1, max(0, (p - 0.2) / 0.55)))
        let shadowFalloff = 1 - p
        let expandShadowOpacity = 0.04 + shadowFalloff * 0.08
        let expandShadowRadius: CGFloat = 2 + shadowFalloff * 6
        let expandShadowY: CGFloat = 2 + shadowFalloff * 5

        return ZStack {
            EurekaColor.neutral600.opacity(0.3)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea(.all)

            RoundedRectangle(cornerRadius: corner)
                .fill(EurekaColor.neutral100)
                .frame(width: w, height: h)
                .shadow(color: .black.opacity(expandShadowOpacity), radius: expandShadowRadius, x: 0, y: expandShadowY)
                .position(x: x + w / 2, y: y + h / 2)

            VStack(spacing: EurekaSpacing.sm) {
                ProgressView()
                Text("Synthesizing your idea…")
                    .eurekaText(EurekaTypography.label, color: EurekaSemanticColor.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .opacity(loadingReveal)
            .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(.all)
        .opacity(synthesisExpandContentOpacity)
        .allowsHitTesting(true)
        .onAppear {
            if reduceMotion {
                synthesisExpandProgress = 1
            } else {
                withAnimation(.easeInOut(duration: Self.synthesisExpandAnimationDuration)) {
                    synthesisExpandProgress = 1
                }
            }
        }
    }

    private static func fallbackSynthesisThumbGlobalFrame() -> CGRect {
        let b = UIScreen.main.bounds
        let trackInset = EurekaSpacing.xxs
        let thumbH = EurekaSize.sliderHeight - trackInset * 2
        let thumbW = EurekaSize.slideActionMinFillWidth
        let horizontalPadding: CGFloat = 24
        let x = horizontalPadding + trackInset
        let y = b.height - 100 - EurekaSize.sliderHeight + trackInset
        return CGRect(x: x, y: y, width: thumbW, height: thumbH)
    }

    private var mainContent: some View {
        ZStack {
            EurekaColor.neutral100
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Full-screen geometry so the hero stays centered; top/bottom chrome are overlays (no vertical reflow).
            tappableRecordingRegion

            VStack(spacing: 0) {
                homeTopChrome

                Spacer()
                    .allowsHitTesting(false)

                bottomSection
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if showsHomeTapHint {
                VStack {
                    Spacer()
                    Text(homeTapHintTitle)
                        .font(EurekaTypography.label.font)
                        .lineSpacing(EurekaTypography.label.lineSpacing)
                        .foregroundStyle(EurekaSemanticColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, Self.homeTapHintBottomPadding)
                        .allowsHitTesting(false)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.25), value: speechManager.transcript.isEmpty)
        .animation(.easeInOut(duration: 0.25), value: isSynthesizing)
        .animation(.easeInOut(duration: 0.25), value: synthesisError != nil)
    }

    /// Drawer + fixed trailing slot so the discard control does not move the bar when it appears.
    @ViewBuilder
    private var homeTopChrome: some View {
        HStack(alignment: .center) {
            EurekaIconButton(
                systemImage: "line.3.horizontal",
                accessibilityLabel: "Open ideas drawer",
                action: {
                    withAnimation(StandardEdgeSwipe.snapAnimation) {
                        drawerOffset = 0
                    }
                }
            )
            .padding(.leading, 8)

            Spacer()

            ZStack {
                Color.clear
                    .frame(width: EurekaSize.touchTarget, height: EurekaSize.touchTarget)
                if !speechManager.transcript.isEmpty {
                    EurekaIconButton(
                        systemImage: "xmark.circle.fill",
                        accessibilityLabel: "Discard draft",
                        action: {
                            synthesisSessionID = UUID()
                            resetSynthesisExpandUI()
                            isSynthesizing = false
                            discardTranscriptDraft()
                            synthesisError = nil
                        }
                    )
                }
            }
            .padding(.trailing, 8)
        }
        .frame(maxWidth: .infinity)
    }

    private var orbVisualState: OrbVisualState {
        if speechManager.isRecording { return .listening }
        return .idle
    }

    /// Fixed hero column: orb + `homeHeroOrbTranscriptGap` + transcript band, centered in the recording area.
    private static let homeHeroWidth: CGFloat = 273
    /// Total column height; listening orb is capped via `homeListeningOrbDiameter` so orb + gap + transcript card fit.
    private static let homeHeroHeight: CGFloat = 350
    /// Space between orb and transcript card (8pt).
    private static let homeHeroOrbTranscriptGap: CGFloat = EurekaSpacing.sm

    /// Square slot for the orb so scaling does not move the centered `homeHero` frame.
    private var homeOrbLayoutSlot: CGFloat {
        min(Self.homeHeroWidth, Self.homeHeroHeight - Self.homeHeroOrbTranscriptGap - homeTranscriptSlotScrollHeight)
    }

    /// Default listening orb is 250pt; capped so orb + `homeHeroOrbTranscriptGap` + transcript fits `homeHeroHeight` (350).
    private var homeListeningOrbDiameter: CGFloat {
        min(250, homeOrbLayoutSlot)
    }

    private var homeHasTranscriptContent: Bool {
        !speechManager.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var homeNormalTranscriptVisible: Bool {
        speechManager.isRecording || homeHasTranscriptContent
    }

    /// Visible viewport: three body lines + `EurekaSpacing.md` top and bottom inside the card.
    private var homeTranscriptSlotScrollHeight: CGFloat {
        EurekaTypography.body.lineHeight * 3 + EurekaSpacing.md * 2
    }

    private var homeTranscriptSlotShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: EurekaRadius.md)
    }

    @ViewBuilder
    private func homeTranscriptSlotCardBackground() -> some View {
        homeTranscriptSlotShape
            .fill(EurekaColor.neutral100)
            .overlay(
                homeTranscriptSlotShape
                    .stroke(EurekaColor.neutral200, lineWidth: EurekaStrokeWidth.xs)
            )
    }

    private func scrollHomeTranscriptToBottom(proxy: ScrollViewProxy) {
        if reduceMotion {
            var t = Transaction()
            t.animation = nil
            withTransaction(t) {
                proxy.scrollTo("homeTranscriptBottom", anchor: .bottom)
            }
        } else {
            withAnimation(.easeOut(duration: 0.15)) {
                proxy.scrollTo("homeTranscriptBottom", anchor: .bottom)
            }
        }
    }

    /// Centered record / stop / resume hint sits this far above the bottom of the screen.
    private static let homeTapHintBottomPadding: CGFloat = 132

    private var showsHomeTapHint: Bool {
        speechManager.errorMessage == nil
            && (speechManager.isSpeechRecognitionAvailable || dismissedSpeechRecognitionUnavailable)
    }

    private var homeTapHintTitle: String {
        if speechManager.isRecording {
            return "Tap screen to stop."
        }
        if !speechManager.transcript.isEmpty {
            return "Tap screen to resume."
        }
        return "Tap screen to record."
    }

    /// Only permission-related copy tells the user to use Settings; don't show the button for generic recording errors.
    private var speechErrorMentionsSettings: Bool {
        guard let msg = speechManager.errorMessage else { return false }
        return msg.lowercased().contains("settings")
    }

    @ViewBuilder
    private var bottomSection: some View {
        VStack(spacing: 8) {
            if let error = synthesisError {
                Text(error)
                    .eurekaText(EurekaTypography.label, color: EurekaColor.error400)
                    .multilineTextAlignment(.center)

                HStack(spacing: 12) {
                    Button("Retry") {
                        synthesisError = nil
                    }
                    .font(EurekaTypography.body.font)
                    .foregroundStyle(.secondary)

                    Button("Save raw notes anyway") {
                        saveRawNotesAndNavigate()
                    }
                    .font(EurekaTypography.body.font)
                    .foregroundStyle(Color.accentColor)
                }
                .padding(.top, 4)
            } else if isSynthesizing, !synthesisExpandActive {
                Text("Synthesizing your idea…")
                    .eurekaText(EurekaTypography.label, color: EurekaSemanticColor.textSecondary)
            } else if !speechManager.transcript.isEmpty {
                // Fixed-height band so the hero does not jump when the slider appears (idle+transcript vs recording).
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: EurekaSpacing.xs + EurekaSize.sliderHeight)
                    .overlay(alignment: .bottom) {
                        if !speechManager.isRecording {
                            EurekaSlideAction(title: "Slide to synthesize", onComplete: { thumbFrame in
                                handleSlideSynthesizeCommit(thumbFrame: thumbFrame)
                            })
                            .transition(.opacity)
                        }
                    }
                    .animation(.easeInOut(duration: 0.25), value: speechManager.isRecording)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, EurekaSpacing.sm)
        .padding(.bottom, 20)
    }

    @ViewBuilder
    private var homeTranscriptSlot: some View {
        let innerPad = EurekaSpacing.md

        Group {
            if let error = speechManager.errorMessage {
                ScrollView {
                    VStack(alignment: .leading, spacing: EurekaSpacing.sm) {
                        HStack {
                            Spacer(minLength: 0)
                            EurekaIconButton(
                                systemImage: "xmark",
                                accessibilityLabel: "Dismiss message",
                                action: { speechManager.errorMessage = nil }
                            )
                        }
                        Text(error)
                            .eurekaText(EurekaTypography.label, color: EurekaColor.error400)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if speechErrorMentionsSettings {
                            Button("Open Settings") {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            }
                            .font(EurekaTypography.body.font)
                            .foregroundStyle(Color.accentColor)
                        }
                        Button("Retry") {
                            speechManager.errorMessage = nil
                            Task { await handleTap() }
                        }
                        .font(EurekaTypography.body.font)
                        .foregroundStyle(Color.accentColor)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(innerPad)
                .frame(height: homeTranscriptSlotScrollHeight)
                .background(homeTranscriptSlotCardBackground())
            } else if !speechManager.isSpeechRecognitionAvailable && !dismissedSpeechRecognitionUnavailable {
                ScrollView {
                    VStack(alignment: .leading, spacing: EurekaSpacing.sm) {
                        HStack {
                            Spacer(minLength: 0)
                            EurekaIconButton(
                                systemImage: "xmark",
                                accessibilityLabel: "Dismiss message",
                                action: { dismissedSpeechRecognitionUnavailable = true }
                            )
                        }
                        Text("Speech recognition isn't available on this device. Try a different device or check that your language is supported.")
                            .eurekaText(EurekaTypography.label, color: EurekaSemanticColor.textSecondary)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(innerPad)
                .frame(height: homeTranscriptSlotScrollHeight)
                .background(homeTranscriptSlotCardBackground())
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        if !speechManager.transcript.isEmpty {
                            Text(speechManager.transcript)
                                .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textPrimary)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Color.clear
                            .frame(height: 1)
                            .id("homeTranscriptBottom")
                    }
                    .padding(innerPad)
                    .frame(height: homeTranscriptSlotScrollHeight)
                    .background(homeTranscriptSlotCardBackground())
                    .onChange(of: speechManager.transcript) { _, _ in
                        guard speechManager.isRecording else { return }
                        scrollHomeTranscriptToBottom(proxy: proxy)
                    }
                    .onChange(of: speechManager.isRecording) { _, isRec in
                        if isRec {
                            scrollHomeTranscriptToBottom(proxy: proxy)
                        }
                    }
                    .onAppear {
                        if speechManager.isRecording {
                            scrollHomeTranscriptToBottom(proxy: proxy)
                        }
                    }
                }
                .opacity(homeNormalTranscriptVisible ? 1 : 0)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: homeNormalTranscriptVisible)
                .allowsHitTesting(homeNormalTranscriptVisible)
            }
        }
        .animation(nil, value: speechManager.transcript)
        .animation(nil, value: speechManager.errorMessage)
    }

    private var tappableRecordingRegion: some View {
        GeometryReader { geo in
            ZStack {
                Color.clear
                    .contentShape(Rectangle())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onTapGesture {
                        Task { await handleTap() }
                    }

                VStack(spacing: Self.homeHeroOrbTranscriptGap) {
                    ZStack {
                        Color.clear
                            .frame(width: homeOrbLayoutSlot, height: homeOrbLayoutSlot)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                Task { await handleTap() }
                            }

                        OrbView(
                            state: orbVisualState,
                            voiceLevel: speechManager.voiceLevel,
                            layoutSlot: homeOrbLayoutSlot,
                            idleOrbSize: 180,
                            listeningOrbSize: homeListeningOrbDiameter
                        )
                        .allowsHitTesting(false)
                    }
                    .frame(width: Self.homeHeroWidth, height: homeOrbLayoutSlot)

                    homeTranscriptSlot
                        .frame(width: Self.homeHeroWidth)
                }
                .frame(width: Self.homeHeroWidth, height: Self.homeHeroHeight)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: speechManager.isSpeechRecognitionAvailable) { _, available in
            if available {
                dismissedSpeechRecognitionUnavailable = false
            }
        }
    }

    private func handleTap() async {
        guard !isProcessingTap else { return }
        isProcessingTap = true
        defer { isProcessingTap = false }

        if speechManager.isRecording {
            speechManager.stopRecording()
            // Brief delay so a final recognition callback can land before we decide the take was empty.
            try? await Task.sleep(for: .milliseconds(200))
            if speechManager.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                speechManager.errorMessage = "We couldn't detect any audio. Make sure your mic isn't blocked and try again."
            } else {
                flushDraftToDisk()
            }
        } else {
            speechManager.errorMessage = nil
            let authorized = await speechManager.requestAuthorization()
            if authorized {
                speechManager.startRecording()
            }
        }
    }

    private func handleSlideSynthesizeCommit(thumbFrame: CGRect) {
        guard !isSynthesizing else { return }
        synthesisError = nil
        let useFrame = thumbFrame.width > 1 && thumbFrame.height > 1 ? thumbFrame : Self.fallbackSynthesisThumbGlobalFrame()
        synthesisExpandFromFrame = useFrame
        synthesisExpandActive = true
        synthesisExpandContentOpacity = 1
        synthesisExpandProgress = reduceMotion ? 1 : 0
        synthesisSessionID = UUID()
        let sessionID = synthesisSessionID
        isSynthesizing = true
        Task {
            await synthesizeForSession(sessionID: sessionID)
        }
    }

    private func synthesizeForSession(sessionID: UUID) async {
        let transcript = await MainActor.run { speechManager.transcript }

        do {
            let result = try await SynthesisService.synthesize(transcript: transcript)
            await MainActor.run {
                guard synthesisSessionID == sessionID else { return }
                let project = ideaStore.makeProject(fromSynthesisResult: result)
                dismissSynthesisExpandThen {
                    synthesizedProject = project
                    cameFromSynthesisForDetail = true
                    discardTranscriptDraft()
                    navigateToDetail = true
                    isSynthesizing = false
                }
            }
        } catch {
            await MainActor.run {
                guard synthesisSessionID == sessionID else { return }
                synthesisError = SynthesisService.userFacingMessage(for: error)
                dismissSynthesisExpandThen {
                    isSynthesizing = false
                }
            }
        }
    }

    private func dismissSynthesisExpandThen(run body: @escaping () -> Void) {
        let shouldFade = !reduceMotion
        if shouldFade {
            withAnimation(.easeOut(duration: 0.22)) {
                synthesisExpandContentOpacity = 0
            }
        }
        let nanos: UInt64 = shouldFade ? 240_000_000 : 0
        Task { @MainActor in
            if nanos > 0 {
                try? await Task.sleep(nanoseconds: nanos)
            }
            resetSynthesisExpandUI()
            body()
        }
    }

    private func resetSynthesisExpandUI() {
        synthesisExpandActive = false
        synthesisExpandProgress = 0
        synthesisExpandContentOpacity = 1
        synthesisExpandFromFrame = .zero
    }

    private func saveRawNotesAndNavigate() {
        let transcript = speechManager.transcript
        let project = ideaStore.makeProjectFromRawNotes(transcript: transcript)
        synthesizedProject = project
        cameFromSynthesisForDetail = true
        synthesisError = nil
        discardTranscriptDraft()
        navigateToDetail = true
    }

    private func scheduleDraftPersist(_ text: String) {
        draftPersistenceTask?.cancel()
        draftPersistenceTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .milliseconds(800))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            DraftTranscriptStore.save(text)
        }
    }

    private func flushDraftToDisk() {
        draftPersistenceTask?.cancel()
        draftPersistenceTask = nil
        DraftTranscriptStore.save(speechManager.transcript)
    }

    private func discardTranscriptDraft() {
        draftPersistenceTask?.cancel()
        draftPersistenceTask = nil
        DraftTranscriptStore.clear()
        speechManager.discardAndReset()
    }

    private func restoreDraftIfAvailable() {
        guard speechManager.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard let text = DraftTranscriptStore.load(),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        speechManager.restoreDraft(text)
    }
}

#Preview {
    NavigationStack {
        HomeView()
            .environmentObject(IdeaStore())
    }
}
