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
                .font(clamped > 0.55 ? .headline : .title3.weight(.semibold))
                .lineLimit(2)
                .foregroundStyle(.primary)
            Text(project.summary)
                .font(clamped > 0.55 ? .subheadline : .body)
                .lineLimit(clamped > 0.55 ? 2 : 8)
                .foregroundStyle(.secondary)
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

    private var mainContent: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: {
                    withAnimation(StandardEdgeSwipe.snapAnimation) {
                        drawerOffset = 0
                    }
                }) {
                    Image(systemName: "line.3.horizontal")
                        .font(.title2)
                }
                .padding()
                Spacer()
                if !speechManager.transcript.isEmpty {
                    Button(action: {
                        discardTranscriptDraft()
                        synthesisError = nil
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                }
            }

            Spacer(minLength: 0)

            tappableRecordingRegion

            Spacer(minLength: 0)

            bottomSection
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
        .animation(.easeInOut(duration: 0.25), value: speechManager.isRecording)
        .animation(.easeInOut(duration: 0.25), value: speechManager.transcript.isEmpty)
        .animation(.easeInOut(duration: 0.25), value: isSynthesizing)
        .animation(.easeInOut(duration: 0.25), value: synthesisError != nil)
    }

    private var orbVisualState: OrbVisualState {
        if speechManager.isRecording { return .listening }
        return .idle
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
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)

                HStack(spacing: 12) {
                    Button("Retry") {
                        synthesisError = nil
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                    Button("Save raw notes anyway") {
                        saveRawNotesAndNavigate()
                    }
                    .font(.subheadline)
                    .foregroundStyle(Color.accentColor)
                }
                .padding(.top, 4)
            } else if isSynthesizing {
                Text("Synthesizing your idea…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if !speechManager.isRecording && !speechManager.transcript.isEmpty {
                SlideToSynthesizeView(onComplete: {
                    Task { await synthesizeAndNavigate() }
                })
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }

    private var tappableRecordingRegion: some View {
        ZStack {
            VStack(spacing: 24) {
                OrbView(state: orbVisualState, voiceLevel: speechManager.voiceLevel)

                VStack(spacing: 8) {
                    if let error = speechManager.errorMessage {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                        if speechErrorMentionsSettings {
                            Button("Open Settings") {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            }
                            .font(.subheadline)
                            .foregroundStyle(Color.accentColor)
                            .padding(.top, 8)
                        }
                    } else if !speechManager.isSpeechRecognitionAvailable {
                        Text("Speech recognition isn't available on this device. Try a different device or check that your language is supported.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    } else {
                        Text("Turn sparks into shippable ideas.\nStart a new idea by tapping the screen to record.")
                            .font(.body)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 32)
                    }

                    if !speechManager.transcript.isEmpty {
                        ScrollView {
                            Text(speechManager.transcript)
                                .font(.body)
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                                .background(
                                    RoundedRectangle(cornerRadius: 16)
                                        .fill(Color(uiColor: .secondarySystemBackground))
                                )
                        }
                        .frame(maxHeight: 220)
                        .padding(.horizontal, 24)
                    }

                    if speechManager.isRecording {
                        Text("Tap screen to stop.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }
                }
            }
            .frame(maxWidth: .infinity)

            Color.clear
                .contentShape(Rectangle())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onTapGesture {
                    Task {
                        await handleTap()
                    }
                }
        }
        .frame(maxWidth: .infinity)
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

    private func synthesizeAndNavigate() async {
        guard !isSynthesizing else { return }
        synthesisError = nil
        isSynthesizing = true

        let transcript = speechManager.transcript

        do {
            let result = try await SynthesisService.synthesize(transcript: transcript)
            let project = ideaStore.makeProject(fromSynthesisResult: result)
            synthesizedProject = project
            cameFromSynthesisForDetail = true
            discardTranscriptDraft()
            navigateToDetail = true
        } catch {
            synthesisError = SynthesisService.userFacingMessage(for: error)
        }

        isSynthesizing = false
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

// MARK: - Slide to Synthesize

private struct SlideToSynthesizeView: View {
    let onComplete: () -> Void

    @State private var dragOffset: CGFloat = 0
    @State private var hasTriggered = false
    @State private var sliderWidth: CGFloat = 300

    private let sliderHeight: CGFloat = 44
    private let threshold: CGFloat = 0.8

    var body: some View {
        ZStack(alignment: .leading) {
            // Background pill
            RoundedRectangle(cornerRadius: sliderHeight / 2)
                .fill(Color(uiColor: .secondarySystemBackground))

            // Progress fill
            RoundedRectangle(cornerRadius: sliderHeight / 2)
                .fill(Color.accentColor)
                .frame(width: max(0, min(dragOffset, sliderWidth)))

            // Label
            Text("Slide to synthesize")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: sliderHeight)
        .contentShape(Rectangle())
        .background(
            GeometryReader { geo in
                Color.clear
                    .preference(key: SliderWidthPreferenceKey.self, value: geo.size.width)
            }
        )
        .onPreferenceChange(SliderWidthPreferenceKey.self) { width in
            if width > 0 { sliderWidth = width }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard !hasTriggered else { return }
                    let effectiveWidth = max(sliderWidth, 100)
                    dragOffset = max(0, min(value.translation.width, effectiveWidth))
                    if dragOffset >= effectiveWidth * threshold {
                        hasTriggered = true
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                        onComplete()
                    }
                }
                .onEnded { value in
                    let effectiveWidth = max(sliderWidth, 100)
                    if !hasTriggered && dragOffset < effectiveWidth * threshold {
                        withAnimation(.easeOut(duration: 0.25)) {
                            dragOffset = 0
                        }
                    }
                }
        )
    }
}

private struct SliderWidthPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

#Preview {
    NavigationStack {
        HomeView()
            .environmentObject(IdeaStore())
    }
}
