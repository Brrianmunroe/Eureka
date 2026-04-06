//
//  HomeView.swift
//  Eureka
//

import Combine
import SwiftUI
import UIKit

/// Batches drawer list geometry before publishing so keyboard-driven global frame changes do not rebuild
/// ``HomeView`` on every display frame.
@MainActor
private final class DrawerListGeometryDebouncer: ObservableObject {
    static let debounceNanoseconds: UInt64 = 56_000_000

    @Published private(set) var rowFrames: [UUID: CGRect] = [:]
    @Published private(set) var topRowFrame: CGRect?

    private var pendingFrames: [UUID: CGRect] = [:]
    private var pendingTop: CGRect?
    private var task: Task<Void, Never>?

    private static func framesRoughlyEqual(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.origin.x - b.origin.x) < 1.5
            && abs(a.origin.y - b.origin.y) < 1.5
            && abs(a.size.width - b.size.width) < 1.5
            && abs(a.size.height - b.size.height) < 1.5
    }

    private func mapsRoughlyEqual(_ a: [UUID: CGRect], _ b: [UUID: CGRect]) -> Bool {
        guard a.count == b.count else { return false }
        for (id, rect) in a {
            guard let other = b[id], Self.framesRoughlyEqual(rect, other) else { return false }
        }
        return true
    }

    private func applyIfChanged(frames: [UUID: CGRect], top: CGRect?) {
        if !mapsRoughlyEqual(rowFrames, frames) {
            rowFrames = frames
        }
        switch (topRowFrame, top) {
        case (nil, nil): break
        case let (a?, b?) where Self.framesRoughlyEqual(a, b): break
        default: topRowFrame = top
        }
    }

    func scheduleMeasurement(frames: [UUID: CGRect], top: CGRect?) {
        pendingFrames = frames
        pendingTop = top
        task?.cancel()
        task = nil
        // First layout after shell reset / drawer open: publish immediately so morph acquire loops see real frames.
        if rowFrames.isEmpty, !frames.isEmpty {
            applyIfChanged(frames: frames, top: top)
            return
        }
        task = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: Self.debounceNanoseconds)
            guard !Task.isCancelled else { return }
            self.applyIfChanged(frames: self.pendingFrames, top: self.pendingTop)
        }
    }

    /// List body removed (e.g. no search matches); cancel pending flush and drop the top-row rect.
    func clearTopRowForEmptyList() {
        task?.cancel()
        task = nil
        if topRowFrame != nil {
            topRowFrame = nil
        }
    }

    /// Applies the latest pending row frames immediately (cancels debounce). Use before measuring the top row for Add-to-Ideas shrink so `topRowFrame` is not one frame stale.
    func flushPendingMeasurementNow() {
        task?.cancel()
        task = nil
        if !pendingFrames.isEmpty || pendingTop != nil {
            applyIfChanged(frames: pendingFrames, top: pendingTop)
        }
    }

    func reset() {
        task?.cancel()
        task = nil
        pendingFrames = [:]
        pendingTop = nil
        rowFrames = [:]
        topRowFrame = nil
    }
}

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

private enum LibraryMorphPhase: Equatable {
    case idle
    case expanding
    case shrinking
}

struct HomeView: View {
    @EnvironmentObject private var ideaStore: IdeaStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.eurekaLaunchHandoffToken) private var launchHandoffToken
    /// Horizontal offset of the drawer: `0` = fully open, `-width` = fully off-screen (home visible).
    @State private var drawerOffset: CGFloat = -UIScreen.main.bounds.width
    /// Captures `drawerOffset` at gesture start for interactive dragging.
    @State private var drawerDragAnchor: CGFloat?
    /// Latest container width (for callbacks outside `GeometryReader`).
    @State private var layoutWidth: CGFloat = UIScreen.main.bounds.width
    @State private var layoutHeight: CGFloat = UIScreen.main.bounds.height
    @State private var showInterruptedAlert = false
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
    /// Wall-clock start of slide-to-synthesize loading (for minimum on-screen duration).
    @State private var synthesisLoadingStartedAt: Date?
    @State private var synthesisRevealWaitTask: Task<Void, Never>?

    private static let synthesisMinimumLoadingDuration: TimeInterval = 6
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
    /// True from Add-to-Ideas tap until shrink teardown completes (blocks double-tap).
    @State private var addToIdeasTransitionInFlight = false
    @StateObject private var speechManager = SpeechRecognitionManager()
    @State private var dismissedSpeechRecognitionUnavailable = false
    @State private var handledLaunchHandoffID: UUID?
    /// Starts at 0 so the first paint after launch is hidden until `playOrbElasticEntrance` runs (previews set handoff token).
    @State private var orbEntranceScale: CGFloat = 0
    @State private var drawerSearchText = ""
    @State private var synthesisOverlayFullGlobalFrame: CGRect = .zero
    @State private var listRowHiddenProjectID: UUID?
    /// Library open: fade title/summary/date on the tapped row (chrome stays).
    @State private var libraryRowLabelFadeProjectID: UUID?
    @State private var libraryRowLabelOpacity: CGFloat = 1
    /// Until overlay commits, blocks a second tap on the same open gesture.
    @State private var libraryRowOpeningLockProjectID: UUID?
    /// Bumped when starting Add-to-Ideas so ``DrawerView`` scrolls the list to the top row.
    @State private var scrollListToTopToken: UUID?
    @StateObject private var drawerListGeometry = DrawerListGeometryDebouncer()
    @State private var backDropFromFrame: CGRect = .zero
    @State private var backDropToFrame: CGRect = .zero
    @State private var backDropProgress: CGFloat = 0
    @State private var backDropInFlight = false
    @State private var drawerScrollToProjectID: UUID?
    @State private var libraryMorphPhase: LibraryMorphPhase = .idle
    @State private var libraryMorphProgress: CGFloat = 0
    @State private var libraryMorphFromFrame: CGRect = .zero
    @State private var libraryMorphToFrame: CGRect = .zero
    @State private var libraryMorphTask: Task<Void, Never>?
    /// Shell `GeometryReader` frame in global space (for global→local row conversion in library morph).
    @State private var homeShellGlobalFrame: CGRect = .zero
    /// Edge-drag dismiss: 0 = full detail, 1 = shrunk to row (`ideaCardMorphWrap` shrink).
    @State private var libraryInteractiveDismissProgress: CGFloat = 0
    /// Row rect in shell-local space captured at open; reused on Back so the morph lands on the same anchor.
    @State private var libraryMorphAnchorRowLocal: CGRect = .zero
    @State private var libraryMorphAnchorProjectID: UUID?

    private var libraryMorphInFlight: Bool {
        libraryMorphPhase != .idle
    }

    /// Library morph rects in the same (local) space as the shell `ZStack` / `ideaCardMorphWrap` parent.
    private func libraryMorphLocalFrames(
        rowGlobal: CGRect,
        contentSize: CGSize,
        hostGlobal: CGRect
    ) -> (rowLocal: CGRect, fullLocal: CGRect) {
        let fullLocal = CGRect(origin: .zero, size: contentSize)
        let host = hostGlobal.width > 2 && hostGlobal.height > 2
            ? hostGlobal
            : CGRect(origin: .zero, size: UIScreen.main.bounds.size)
        let rowLocal = rowGlobal.offsetBy(dx: -host.minX, dy: -host.minY)
        return (rowLocal, fullLocal)
    }

    private func ensureLibraryInteractiveMorphFrames(width W: CGFloat, contentHeight: CGFloat, projectId: UUID) {
        let fullL = CGRect(origin: .zero, size: CGSize(width: W, height: contentHeight))
        let rowL: CGRect
        if libraryMorphAnchorProjectID == projectId, libraryMorphAnchorRowLocal.width > 2 {
            rowL = libraryMorphAnchorRowLocal
        } else {
            let rowG = drawerListGeometry.rowFrames[projectId] ?? fallbackTopRowFrame(width: W)
            rowL = libraryMorphLocalFrames(
                rowGlobal: rowG,
                contentSize: CGSize(width: W, height: contentHeight),
                hostGlobal: homeShellGlobalFrame
            ).rowLocal
        }
        libraryMorphFromFrame = fullL
        libraryMorphToFrame = rowL
    }

    /// Dismisses library overlay (shell); drawer stays open (`drawerOffset` unchanged).
    private var dismissLibraryOverlay: () -> Void {
        {
            libraryMorphTask?.cancel()
            libraryMorphTask = nil
            libraryOverlayDismissTask?.cancel()
            libraryOverlayDismissTask = nil
            libraryOverlayProject = nil
            libraryDetailSlide = 0
            libraryMorphPhase = .idle
            libraryMorphProgress = 0
            libraryMorphFromFrame = .zero
            libraryMorphToFrame = .zero
            libraryInteractiveDismissProgress = 0
            libraryMorphAnchorRowLocal = .zero
            libraryMorphAnchorProjectID = nil
            libraryDetailDragAnchor = nil
            libraryEdgeGestureLockedHorizontal = false
        }
    }

    /// Resets row-level visual locks separately from overlay teardown so morph completion
    /// and row reappearance do not occur in the same compositing frame.
    private func clearLibraryRowVisualState() {
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            listRowHiddenProjectID = nil
            libraryRowLabelFadeProjectID = nil
            libraryRowLabelOpacity = 1
            libraryRowOpeningLockProjectID = nil
        }
    }

    /// Restores drawer row visibility first, then removes the detail overlay on the next runloop
    /// tick so we don't show a one-frame blank drawer state during handoff.
    private func dismissLibraryOverlayAfterRowRestore() {
        clearLibraryRowVisualState()
        DispatchQueue.main.async {
            dismissLibraryOverlay()
        }
    }

    // MARK: - Add-to-Ideas morph (lerping shell + uniform detail scale + centered row preview fade)

    /// Cancels an in-flight add animation and clears transient UI (backgrounding, teardown).
    private func abortAddToIdeasFlightIfNeeded() {
        backDropTask?.cancel()
        backDropTask = nil
        listRowHiddenProjectID = nil
        addToIdeasTransitionInFlight = false
        backDropInFlight = false
        backDropProgress = 0
        drawerListGeometry.clearTopRowForEmptyList()
        backDropFromFrame = .zero
        backDropToFrame = .zero
    }

    private func addDraftProjectToDrawer(_ project: IdeaProject) {
        guard !addToIdeasTransitionInFlight else { return }

        if reduceMotion {
            drawerSearchText = ""
            if !ideaStore.projects.contains(where: { $0.id == project.id }) {
                ideaStore.insertProjectAtTop(project)
            }
            backDropTask?.cancel()
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.75)
            var instantDrawer = Transaction()
            instantDrawer.disablesAnimations = true
            withTransaction(instantDrawer) {
                drawerOffset = 0
                libraryDetailSlide = 0
            }
            let fade = Double(StandardEdgeSwipe.AddToIdeasMotion.reduceMotionCrossfadeMs) / 1000.0
            withAnimation(.easeOut(duration: fade)) {
                synthesisExpandContentOpacity = 0
            }
            backDropTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(Int(StandardEdgeSwipe.AddToIdeasMotion.reduceMotionCrossfadeMs)))
                guard !Task.isCancelled else { return }
                dismissSynthesisResultOverlay(cancelPendingAddToIdeasWork: false)
                backDropTask = nil
            }
            return
        }

        backDropTask?.cancel()

        drawerSearchText = ""
        scrollListToTopToken = UUID()

        if !ideaStore.projects.contains(where: { $0.id == project.id }) {
            ideaStore.insertProjectAtTop(project)
        }

        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.85)

        let W = layoutWidth
        var from = synthesisOverlayFullGlobalFrame
        if from.width < 2 || from.height < 2 {
            from = CGRect(x: 0, y: 0, width: W, height: layoutHeight)
        }

        addToIdeasTransitionInFlight = true
        listRowHiddenProjectID = project.id
        backDropFromFrame = from
        backDropToFrame = fallbackTopRowFrame(width: W)
        backDropProgress = 0
        backDropInFlight = true

        // Drawer opens invisibly under the full-screen synthesis overlay (no horizontal slide for the user).
        var instantDrawer = Transaction()
        instantDrawer.disablesAnimations = true
        withTransaction(instantDrawer) {
            drawerOffset = 0
            libraryDetailSlide = 0
        }

        let drawerSettleMs = StandardEdgeSwipe.AddToIdeasMetrics.drawerOpenSettleBeforeMeasureMs
        let layoutMs = StandardEdgeSwipe.AddToIdeasMetrics.layoutYieldBeforeShrinkMs
        let settleMs = StandardEdgeSwipe.AddToIdeasMetrics.explicitShrinkSettleMs

        backDropTask = Task { @MainActor in
            if drawerSettleMs > 0 {
                try? await Task.sleep(for: .milliseconds(Int(drawerSettleMs)))
                if Task.isCancelled { return }
            }
            if layoutMs > 0 {
                try? await Task.sleep(for: .milliseconds(Int(layoutMs)))
                if Task.isCancelled { return }
            }

            await Task.yield()
            await Task.yield()
            if Task.isCancelled { return }

            drawerListGeometry.flushPendingMeasurementNow()

            let (toFrame, _) = await acquireStableTopRowFrame(width: W)
            if Task.isCancelled { return }

            backDropToFrame = toFrame

            await Task.yield()
            if Task.isCancelled { return }

            withAnimation(StandardEdgeSwipe.addToIdeasExplicitShrinkAnimation) {
                backDropProgress = 1
            }

            try? await Task.sleep(for: .milliseconds(Int(settleMs)))
            if Task.isCancelled { return }

            dismissSynthesisResultOverlay(cancelPendingAddToIdeasWork: false)

            listRowHiddenProjectID = nil
            backDropProgress = 0
            backDropInFlight = false
            addToIdeasTransitionInFlight = false
            drawerListGeometry.clearTopRowForEmptyList()
            backDropFromFrame = .zero
            backDropToFrame = .zero

            backDropTask = nil
        }
    }

    /// After list lays out, return a stable first-row global frame (or fallback).
    @MainActor
    private func acquireStableTopRowFrame(width W: CGFloat) async -> (CGRect, Bool) {
        let fallback = fallbackTopRowFrame(width: W)
        let stepMs = Int(StandardEdgeSwipe.AddToIdeasMetrics.topRowFrameAcquireSleepMs)
        let maxPasses = StandardEdgeSwipe.AddToIdeasMetrics.topRowFrameAcquireMaxPasses
        var previous: CGRect?
        for pass in 0..<maxPasses {
            if Task.isCancelled {
                if let f = drawerListGeometry.topRowFrame {
                    return (f, true)
                }
                return (fallback, false)
            }
            await Task.yield()
            if let f = drawerListGeometry.topRowFrame, f.width > 2, f.height > 2 {
                if let p = previous, framesRoughlyEqual(p, f) {
                    return (f, true)
                }
                previous = f
            }
            if pass + 1 < maxPasses {
                try? await Task.sleep(for: .milliseconds(stepMs))
            }
        }
        if let f = drawerListGeometry.topRowFrame {
            return (f, true)
        }
        return (fallback, false)
    }

    /// After list lays out, return a stable global frame for the row with ``projectId`` (or fallback).
    @MainActor
    private func acquireStableRowFrame(projectId: UUID, width W: CGFloat) async -> CGRect {
        let fallback = fallbackTopRowFrame(width: W)
        let stepMs = Int(StandardEdgeSwipe.AddToIdeasMetrics.topRowFrameAcquireSleepMs)
        let maxPasses = StandardEdgeSwipe.AddToIdeasMetrics.topRowFrameAcquireMaxPasses
        var previous: CGRect?
        for pass in 0..<maxPasses {
            if Task.isCancelled {
                return drawerListGeometry.rowFrames[projectId] ?? fallback
            }
            await Task.yield()
            if let f = drawerListGeometry.rowFrames[projectId], f.width > 2, f.height > 2 {
                if let p = previous, framesRoughlyEqual(p, f) {
                    return f
                }
                previous = f
            }
            if pass + 1 < maxPasses {
                try? await Task.sleep(for: .milliseconds(stepMs))
            }
        }
        return drawerListGeometry.rowFrames[projectId] ?? fallback
    }

    private func framesRoughlyEqual(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.origin.x - b.origin.x) < 1.5
            && abs(a.origin.y - b.origin.y) < 1.5
            && abs(a.size.width - b.size.width) < 1.5
            && abs(a.size.height - b.size.height) < 1.5
    }

    private func fallbackTopRowFrame(width W: CGFloat) -> CGRect {
        CGRect(
            x: 16,
            y: 124,
            width: max(220, W - 32),
            height: 78
        )
    }

    private func openLibraryOverlay(with project: IdeaProject, width W: CGFloat, height H: CGFloat, hostGlobal: CGRect) {
        guard !addToIdeasTransitionInFlight, !backDropInFlight else { return }
        guard libraryMorphPhase == .idle else { return }
        libraryMorphTask?.cancel()

        if let prev = libraryRowLabelFadeProjectID, prev != project.id {
            libraryRowLabelFadeProjectID = nil
            libraryRowLabelOpacity = 1
        }

        libraryRowOpeningLockProjectID = project.id
        libraryRowLabelFadeProjectID = project.id
        libraryRowLabelOpacity = 1
        if reduceMotion {
            libraryRowLabelOpacity = 0
        } else {
            withAnimation(.easeOut(duration: StandardEdgeSwipe.AddToIdeasMotion.libraryListRowLabelFadeOutDuration)) {
                libraryRowLabelOpacity = 0
            }
        }

        if reduceMotion {
            libraryRowOpeningLockProjectID = nil
            libraryDetailSlide = 0
            libraryInteractiveDismissProgress = 0
            libraryOverlayProject = project
            listRowHiddenProjectID = project.id
            return
        }

        let openingProjectId = project.id
        libraryMorphTask = Task { @MainActor in
            let rowGlobal = await acquireStableRowFrame(projectId: openingProjectId, width: W)
            let (rowLocal, fullLocal) = libraryMorphLocalFrames(
                rowGlobal: rowGlobal,
                contentSize: CGSize(width: W, height: H),
                hostGlobal: hostGlobal
            )

            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                libraryOverlayProject = project
                libraryRowOpeningLockProjectID = nil
                libraryDetailSlide = 0
                libraryInteractiveDismissProgress = 0
                libraryMorphPhase = .expanding
                libraryMorphProgress = 0
                libraryMorphFromFrame = rowLocal
                libraryMorphToFrame = fullLocal
                libraryMorphAnchorRowLocal = rowLocal
                libraryMorphAnchorProjectID = project.id
            }

            await Task.yield()
            if Task.isCancelled {
                if listRowHiddenProjectID == openingProjectId {
                    listRowHiddenProjectID = nil
                }
                if libraryRowOpeningLockProjectID == openingProjectId {
                    libraryRowOpeningLockProjectID = nil
                }
                if libraryRowLabelFadeProjectID == openingProjectId {
                    libraryRowLabelFadeProjectID = nil
                    libraryRowLabelOpacity = 1
                }
                libraryMorphPhase = .idle
                libraryMorphProgress = 0
                libraryMorphTask = nil
                return
            }

            listRowHiddenProjectID = openingProjectId

            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.85)

            withAnimation(StandardEdgeSwipe.addToIdeasExplicitShrinkAnimation) {
                libraryMorphProgress = 1
            }

            try? await Task.sleep(for: .milliseconds(Int(StandardEdgeSwipe.AddToIdeasMetrics.explicitShrinkSettleMs)))
            if Task.isCancelled {
                if listRowHiddenProjectID == openingProjectId {
                    listRowHiddenProjectID = nil
                }
                if libraryRowOpeningLockProjectID == openingProjectId {
                    libraryRowOpeningLockProjectID = nil
                }
                if libraryRowLabelFadeProjectID == openingProjectId {
                    libraryRowLabelFadeProjectID = nil
                    libraryRowLabelOpacity = 1
                }
                libraryMorphPhase = .idle
                libraryMorphProgress = 0
                libraryMorphTask = nil
                return
            }

            libraryMorphPhase = .idle
            libraryMorphProgress = 0
            listRowHiddenProjectID = nil
            libraryRowLabelFadeProjectID = nil
            libraryRowLabelOpacity = 1
            libraryMorphTask = nil
        }
    }

    private func beginLibraryMorphDismiss() {
        guard let project = libraryOverlayProject else { return }
        guard libraryMorphPhase == .idle else { return }
        guard !addToIdeasTransitionInFlight, !backDropInFlight else { return }

        libraryOverlayDismissTask?.cancel()
        libraryOverlayDismissTask = nil
        libraryMorphTask?.cancel()

        if reduceMotion {
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.75)
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                libraryDetailSlide = 0
                libraryInteractiveDismissProgress = 0
            }
            dismissLibraryOverlayAfterRowRestore()
            return
        }

        libraryInteractiveDismissProgress = 0

        libraryMorphTask = Task { @MainActor in
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                libraryDetailSlide = 0
            }

            let W = layoutWidth
            let host = homeShellGlobalFrame
            let fullLocal = CGRect(origin: .zero, size: CGSize(width: W, height: layoutHeight))
            let rowLocal: CGRect
            if libraryMorphAnchorProjectID == project.id, libraryMorphAnchorRowLocal.width > 2 {
                rowLocal = libraryMorphAnchorRowLocal
            } else {
                let rowGlobal = await acquireStableRowFrame(projectId: project.id, width: layoutWidth)
                rowLocal = libraryMorphLocalFrames(
                    rowGlobal: rowGlobal,
                    contentSize: CGSize(width: W, height: layoutHeight),
                    hostGlobal: host
                ).rowLocal
            }

            if Task.isCancelled {
                listRowHiddenProjectID = nil
                libraryMorphPhase = .idle
                libraryMorphProgress = 0
                libraryMorphTask = nil
                return
            }

            listRowHiddenProjectID = project.id
            libraryMorphPhase = .shrinking
            libraryMorphProgress = 0
            libraryMorphFromFrame = fullLocal
            libraryMorphToFrame = rowLocal

            await Task.yield()
            if Task.isCancelled {
                listRowHiddenProjectID = nil
                libraryMorphPhase = .idle
                libraryMorphProgress = 0
                libraryMorphTask = nil
                return
            }

            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.85)

            withAnimation(StandardEdgeSwipe.addToIdeasExplicitShrinkAnimation) {
                libraryMorphProgress = 1
            }

            try? await Task.sleep(for: .milliseconds(Int(StandardEdgeSwipe.AddToIdeasMetrics.explicitShrinkSettleMs)))
            if Task.isCancelled {
                listRowHiddenProjectID = nil
                libraryMorphPhase = .idle
                libraryMorphProgress = 0
                libraryMorphTask = nil
                return
            }

            dismissLibraryOverlayAfterRowRestore()
            libraryMorphTask = nil
        }
    }

    private func abortLibraryMorphIfNeeded() {
        libraryMorphTask?.cancel()
        libraryMorphTask = nil
        libraryOverlayDismissTask?.cancel()
        libraryOverlayDismissTask = nil
        let wasInteractiveOnly = libraryMorphPhase == .idle && libraryInteractiveDismissProgress > 0
        libraryInteractiveDismissProgress = 0
        libraryDetailDragAnchor = nil
        libraryEdgeGestureLockedHorizontal = false
        if wasInteractiveOnly {
            listRowHiddenProjectID = nil
            libraryRowLabelFadeProjectID = nil
            libraryRowLabelOpacity = 1
        }
        guard libraryMorphInFlight else { return }
        libraryMorphPhase = .idle
        libraryMorphProgress = 0
        libraryMorphFromFrame = .zero
        libraryMorphToFrame = .zero
        listRowHiddenProjectID = nil
        libraryRowLabelFadeProjectID = nil
        libraryRowLabelOpacity = 1
        libraryRowOpeningLockProjectID = nil
    }

    private func completeInteractiveLibraryDismiss() {
        guard libraryOverlayProject != nil else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.85)
        withAnimation(StandardEdgeSwipe.addToIdeasExplicitShrinkAnimation) {
            libraryInteractiveDismissProgress = 1
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(StandardEdgeSwipe.AddToIdeasMetrics.explicitShrinkSettleMs)))
            dismissLibraryOverlayAfterRowRestore()
        }
    }

    /// Clears the slide-to-synthesize / save-raw full-screen result shell (not used for library overlay detail).
    /// - Parameter cancelPendingAddToIdeasWork: When `true` (default), cancels an in-flight shrink and clears backdrop state—use for user cancel / teardown. When `false`, only tears down the synthesis overlay shell (caller owns backdrop cleanup); required when ``backDropTask`` invokes this after a successful add.
    private func dismissSynthesisResultOverlay(cancelPendingAddToIdeasWork: Bool = true) {
        if cancelPendingAddToIdeasWork {
            abortAddToIdeasFlightIfNeeded()
        }
        cancelSynthesisRevealWaitTask()
        synthesizedProject = nil
        resetSynthesisExpandUI()
    }

    private func cancelSynthesisRevealWaitTask() {
        synthesisRevealWaitTask?.cancel()
        synthesisRevealWaitTask = nil
    }

    /// Resets only shell/navigation state so a fresh launch lands on Home.
    /// Draft transcript state is intentionally preserved.
    private func resetToHomeShell(width W: CGFloat) {
        synthesizedProject = nil
        libraryOverlayDismissTask?.cancel()
        libraryOverlayDismissTask = nil
        libraryOverlayProject = nil
        libraryDetailSlide = 0
        libraryDetailDragAnchor = nil
        libraryEdgeGestureLockedHorizontal = false
        backDropTask?.cancel()
        backDropTask = nil
        drawerSearchText = ""
        Self.dismissKeyboard()
        synthesisOverlayFullGlobalFrame = .zero
        listRowHiddenProjectID = nil
        backDropFromFrame = .zero
        backDropToFrame = .zero
        backDropProgress = 0
        backDropInFlight = false
        addToIdeasTransitionInFlight = false
        scrollListToTopToken = nil
        drawerDragAnchor = nil
        drawerOffset = -W
        synthesisSessionID = UUID()
        synthesisExpandActive = false
        synthesisExpandProgress = 0
        synthesisExpandContentOpacity = 1
        synthesisExpandFromFrame = .zero
        isSynthesizing = false
        cancelSynthesisRevealWaitTask()
        synthesisLoadingStartedAt = nil
        drawerListGeometry.reset()
        drawerScrollToProjectID = nil
        libraryMorphTask?.cancel()
        libraryMorphTask = nil
        libraryMorphPhase = .idle
        libraryMorphProgress = 0
        libraryMorphFromFrame = .zero
        libraryMorphToFrame = .zero
        libraryInteractiveDismissProgress = 0
        libraryMorphAnchorRowLocal = .zero
        libraryMorphAnchorProjectID = nil
        homeShellGlobalFrame = .zero
        libraryRowLabelFadeProjectID = nil
        libraryRowLabelOpacity = 1
        libraryRowOpeningLockProjectID = nil
    }

    private static func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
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
                        Self.dismissKeyboard()
                        withAnimation(StandardEdgeSwipe.snapAnimation) {
                            drawerOffset = -W
                        }
                    }
                    .zIndex(0.5)

                DrawerView(
                    searchText: $drawerSearchText,
                    onClose: {
                        Self.dismissKeyboard()
                        withAnimation(StandardEdgeSwipe.snapAnimation) {
                            drawerOffset = -layoutWidth
                        }
                    },
                    onSelectIdea: { project in
                        openLibraryOverlay(
                            with: project,
                            width: W,
                            height: geometry.size.height,
                            hostGlobal: geometry.frame(in: .global)
                        )
                    },
                    hiddenListRowProjectID: listRowHiddenProjectID,
                    libraryRowLabelFadeProjectID: libraryRowLabelFadeProjectID,
                    libraryRowLabelOpacity: libraryRowLabelOpacity,
                    libraryRowOpeningLockProjectID: libraryRowOpeningLockProjectID,
                    libraryOverlaySelectedProjectID: libraryOverlayProject?.id,
                    scrollListToTopToken: scrollListToTopToken,
                    scrollToProjectID: $drawerScrollToProjectID,
                    onDrawerMeasurementChange: { frames, top in
                        drawerListGeometry.scheduleMeasurement(frames: frames, top: top)
                    },
                    onDrawerTopRowClear: {
                        drawerListGeometry.clearTopRowForEmptyList()
                    }
                )
                .environmentObject(ideaStore)
                .frame(width: W)
                .offset(x: drawerOffset)
                .zIndex(1)

                if let project = libraryOverlayProject {
                    let detailBlock = IdeaDetailView(
                        project: project,
                        cameFromSynthesis: false,
                        onViewLibrary: nil,
                        onBackToDrawer: { beginLibraryMorphDismiss() },
                        onAddToDrawer: nil,
                        shellSafeAreaInsets: geometry.safeAreaInsets
                    )
                    .environmentObject(ideaStore)

                    let detailShell = ZStack {
                        EurekaColor.neutral100
                            .ignoresSafeArea(.all)
                        detailBlock
                    }
                    .frame(width: W, height: geometry.size.height)

                    Group {
                        if libraryMorphPhase != .idle {
                            ideaCardMorphWrap(
                                progress: libraryMorphProgress,
                                from: libraryMorphFromFrame,
                                to: libraryMorphToFrame,
                                isShrink: libraryMorphPhase == .shrinking,
                                libraryStaggeredFade: true,
                                detail: { detailShell },
                                preview: {
                                    AddToIdeasRowPreviewView(
                                        project: project,
                                        contentWidth: max(
                                            (libraryMorphPhase == .shrinking
                                                ? libraryMorphToFrame
                                                : libraryMorphFromFrame).width,
                                            1
                                        )
                                    )
                                }
                            )
                            .allowsHitTesting(false)
                        } else if libraryInteractiveDismissProgress > 0 {
                            ideaCardMorphWrap(
                                progress: libraryInteractiveDismissProgress,
                                from: libraryMorphFromFrame,
                                to: libraryMorphToFrame,
                                isShrink: true,
                                libraryStaggeredFade: true,
                                detail: { detailShell },
                                preview: {
                                    AddToIdeasRowPreviewView(
                                        project: project,
                                        contentWidth: max(libraryMorphToFrame.width, 1)
                                    )
                                }
                            )
                            .allowsHitTesting(false)
                        } else {
                            detailShell
                        }
                    }
                    .zIndex(2)
                }

            }
            // Edge gestures must stay on **fixed** screen space. Open was on `mainContent` (ok); close was on
            // the sliding `DrawerView`, so drag math used a moving frame and felt tighter than opening.
            .overlay(alignment: .leading) {
                if libraryOverlayProject != nil, libraryMorphPhase == .idle {
                    libraryDetailEdgeSwipeStrip(
                        width: W,
                        contentHeight: geometry.size.height,
                        safeAreaTop: geometry.safeAreaInsets.top
                    )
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
                        let fullG = geo.frame(in: .global)
                        synthesisOverlayContent(
                            fullGlobal: fullG,
                            shellSafeArea: geometry.safeAreaInsets
                        )
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea(.all)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: synthesisOverlayShowsDetail)
                }
            }
            // Red banner only at top; primary/secondary actions live in `bottomSection` (replace slide-to-synthesize).
            .overlay(alignment: .top) {
                if let msg = synthesisError {
                    EurekaErrorBanner(message: msg)
                        .padding(.top, geometry.safeAreaInsets.top + EurekaSpacing.screenHeaderTopInset)
                        .padding(.horizontal, EurekaSpacing.md)
                        .frame(maxWidth: .infinity)
                        .transition(.opacity)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: synthesisError)
                } else if let kind = speechManager.recordingInterruptionKind {
                    EurekaErrorBanner(message: recordingInterruptionBannerMessage(for: kind))
                        .padding(.top, geometry.safeAreaInsets.top + EurekaSpacing.screenHeaderTopInset)
                        .padding(.horizontal, EurekaSpacing.md)
                        .frame(maxWidth: .infinity)
                        .transition(.opacity)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: speechManager.recordingInterruptionKind)
                }
            }
            .onAppear {
                layoutWidth = W
                layoutHeight = geometry.size.height
                homeShellGlobalFrame = geometry.frame(in: .global)
                applyInitialHomeShellIfNeeded(width: W)
                drawerOffset = min(0, max(-W, drawerOffset))
            }
            .onChange(of: W) { _, newW in
                layoutWidth = newW
                homeShellGlobalFrame = geometry.frame(in: .global)
                applyInitialHomeShellIfNeeded(width: newW)
                drawerOffset = min(0, max(-newW, drawerOffset))
                libraryDetailSlide = min(newW, max(0, libraryDetailSlide))
            }
            .onChange(of: geometry.size.height) { _, newH in
                layoutHeight = newH
                homeShellGlobalFrame = geometry.frame(in: .global)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(edges: .bottom)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                abortAddToIdeasFlightIfNeeded()
                abortLibraryMorphIfNeeded()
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
            abortAddToIdeasFlightIfNeeded()
            abortLibraryMorphIfNeeded()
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
    }

    /// After synthesis (or save-raw), the same full-screen shell shows `IdeaDetailView` instead of dismissing and pushing.
    private var synthesisOverlayShowsDetail: Bool {
        !isSynthesizing && synthesizedProject != nil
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
        if target <= -W + 1 { Self.dismissKeyboard() }
        withAnimation(StandardEdgeSwipe.snapAnimation) {
            drawerOffset = target
        }
        StandardEdgeSwipe.playCommitHaptic()
    }

    private func settleDrawerWithoutVelocity(width W: CGFloat) {
        let target = StandardEdgeSwipe.nearestDrawerEndpoint(width: W, currentOffset: drawerOffset)
        if target <= -W + 1 { Self.dismissKeyboard() }
        withAnimation(StandardEdgeSwipe.snapAnimation) {
            drawerOffset = target
        }
    }

    // MARK: - Library idea overlay edge (same strip geometry + gesture as `drawerEdgeSwipeStrip`)

    /// Leading strip stays **below** the idea chrome so the back button (top-left) is not covered by `highPriorityGesture`.
    private func libraryDetailEdgeSwipeStrip(width W: CGFloat, contentHeight: CGFloat, safeAreaTop: CGFloat) -> some View {
        /// Matches `DrawerView.drawerHeader` + leading control: sm + touch row + sm (not the looser synthesis top inset).
        let headerReserve = EurekaSpacing.sm + EurekaSpacing.xxl + EurekaSpacing.sm
        let dragRange = W * max(StandardEdgeSwipe.Metrics.snapTravelFraction, 0.35)
        let hitWidth = libraryInteractiveDismissProgress > 0
            ? max(W * 0.45, StandardEdgeSwipe.Metrics.edgeWidth)
            : StandardEdgeSwipe.Metrics.edgeWidth
        return VStack(spacing: 0) {
            Color.clear
                .frame(height: safeAreaTop + headerReserve)
                .allowsHitTesting(false)
            HStack(spacing: 0) {
                Color.clear
                    .frame(width: hitWidth)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .animation(nil, value: libraryInteractiveDismissProgress > 0)
                    .highPriorityGesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                if reduceMotion { return }
                                let t = value.translation
                                if abs(t.width) < StandardEdgeSwipe.Metrics.dragDeadzone,
                                   abs(t.height) < StandardEdgeSwipe.Metrics.dragDeadzone { return }
                                if abs(t.width) >= abs(t.height) {
                                    if !libraryEdgeGestureLockedHorizontal,
                                       let pid = libraryOverlayProject?.id {
                                        libraryEdgeGestureLockedHorizontal = true
                                        ensureLibraryInteractiveMorphFrames(
                                            width: W,
                                            contentHeight: contentHeight,
                                            projectId: pid
                                        )
                                    }
                                }
                                guard libraryEdgeGestureLockedHorizontal else { return }
                                libraryInteractiveDismissProgress = min(1, max(0, t.width / max(dragRange, 1)))
                                if libraryInteractiveDismissProgress > 0.02, let pid = libraryOverlayProject?.id {
                                    listRowHiddenProjectID = pid
                                }
                            }
                            .onEnded { value in
                                defer {
                                    libraryEdgeGestureLockedHorizontal = false
                                }
                                if reduceMotion {
                                    let t = value.translation
                                    let horizontal = abs(t.width) >= abs(t.height)
                                    if horizontal, t.width > StandardEdgeSwipe.Metrics.dragDeadzone * 2 {
                                        beginLibraryMorphDismiss()
                                    }
                                    return
                                }
                                let hadHorizontalBackIntent = libraryEdgeGestureLockedHorizontal
                                    || libraryInteractiveDismissProgress > 0.02
                                let verticalDominant = abs(value.translation.width) < abs(value.translation.height)
                                if !hadHorizontalBackIntent && verticalDominant {
                                    settleLibraryInteractiveDismiss(width: W)
                                } else {
                                    finishLibraryInteractiveDismissSnap(width: W, gesture: value)
                                }
                            }
                    )
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ignoresSafeArea(edges: [.vertical, .leading])
    }

    private func finishLibraryInteractiveDismissSnap(width W: CGFloat, gesture: DragGesture.Value) {
        let fakeSlide = libraryInteractiveDismissProgress * max(W, 1)
        let target = StandardEdgeSwipe.snapOverlaySlideLikeDrawer(
            width: W,
            translation: gesture.translation.width,
            currentSlide: fakeSlide,
            gesture: gesture
        )
        if target >= W - 0.5 {
            completeInteractiveLibraryDismiss()
            StandardEdgeSwipe.playCommitHaptic()
            return
        }
        withAnimation(StandardEdgeSwipe.snapAnimation) {
            libraryInteractiveDismissProgress = 0
        }
        listRowHiddenProjectID = nil
        StandardEdgeSwipe.playCommitHaptic()
    }

    private func settleLibraryInteractiveDismiss(width W: CGFloat) {
        let fakeSlide = libraryInteractiveDismissProgress * max(W, 1)
        let nearest = StandardEdgeSwipe.nearestOverlaySlideEndpointLikeDrawer(width: W, currentSlide: fakeSlide)
        if nearest >= W - 0.5 {
            completeInteractiveLibraryDismiss()
            StandardEdgeSwipe.playCommitHaptic()
            return
        }
        withAnimation(StandardEdgeSwipe.snapAnimation) {
            libraryInteractiveDismissProgress = 0
        }
        listRowHiddenProjectID = nil
    }

    private static let synthesisExpandAnimationDuration: TimeInterval = 0.3

    // MARK: - Error chrome (banner top via overlay; actions in `bottomSection` replace slider)

    private func recordingInterruptionBannerMessage(for kind: RecordingInterruptionKind) -> String {
        switch kind {
        case .incomingCall:
            return "Your call interrupted the recording.\nYour audio has been auto-saved."
        case .lowBattery:
            return "Your battery is low.\nYour recording has been auto-saved."
        case .lowStorage:
            return "You're running low on storage.\nFree up space to continue."
        case .maxLength:
            return "You've hit the maximum recording length.\nYour audio has been auto-saved."
        case .corruptedAudio:
            return "There was a problem with your recording.\nPlease re-record your idea."
        }
    }

    @ViewBuilder
    private func recordingInterruptionBottomActions(for kind: RecordingInterruptionKind) -> some View {
        switch kind {
        case .incomingCall:
            EurekaErrorActionStack(
                primaryTitle: "Resume",
                primaryAction: {
                    speechManager.recordingInterruptionKind = nil
                    Task { await handleTap() }
                },
                secondaryTitle: "Discard",
                secondaryAction: {
                    speechManager.recordingInterruptionKind = nil
                    discardTranscriptDraft()
                }
            )
        case .lowBattery:
            EurekaErrorActionStack(
                primaryTitle: "Continue",
                primaryAction: {
                    speechManager.recordingInterruptionKind = nil
                    Task { await handleTap() }
                },
                secondaryTitle: "Save and Exit",
                secondaryAction: {
                    speechManager.recordingInterruptionKind = nil
                    flushDraftToDisk()
                }
            )
        case .lowStorage:
            EurekaErrorActionStack(
                primaryTitle: "Settings",
                primaryAction: {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                },
                secondaryTitle: "Retry",
                secondaryAction: {
                    speechManager.recordingInterruptionKind = nil
                    Task { await handleTap() }
                }
            )
        case .maxLength:
            EurekaErrorActionStack(
                primaryTitle: "Proceed to Processing",
                primaryAction: {
                    speechManager.recordingInterruptionKind = nil
                    handleSlideSynthesizeCommit(thumbFrame: .zero)
                }
            )
        case .corruptedAudio:
            EurekaErrorActionStack(
                primaryTitle: "OK",
                primaryAction: {
                    speechManager.recordingInterruptionKind = nil
                    discardTranscriptDraft()
                }
            )
        }
    }

    /// Card morph: lerp shell rect **from** → **to**; detail uses **uniform** scale; row preview crossfades (shrink = overlay→row, expand = row→overlay).
    private func ideaCardMorphWrap<Detail: View, Preview: View>(
        progress: CGFloat,
        from fromFrame: CGRect,
        to toFrame: CGRect,
        isShrink: Bool,
        libraryStaggeredFade: Bool = false,
        @ViewBuilder detail: () -> Detail,
        @ViewBuilder preview: () -> Preview
    ) -> some View {
        let p = min(1, max(0, progress))
        let layoutW = max(isShrink ? fromFrame.width : toFrame.width, 1)
        let layoutH = max(isShrink ? fromFrame.height : toFrame.height, 1)
        let w = fromFrame.width + (toFrame.width - fromFrame.width) * p
        let h = fromFrame.height + (toFrame.height - fromFrame.height) * p
        let x = fromFrame.minX + (toFrame.minX - fromFrame.minX) * p
        let y = fromFrame.minY + (toFrame.minY - fromFrame.minY) * p
        let uniformScale = min(w / layoutW, h / layoutH)
        let c0 = StandardEdgeSwipe.AddToIdeasMotion.flightCornerStart
        let c1 = StandardEdgeSwipe.AddToIdeasMotion.flightCornerEnd
        let corner = c0 + (c1 - c0) * p
        let lift = 1 - p
        let shadowOpacity = 0.04 + 0.11 * lift
        let shadowRadius: CGFloat = 3 + 13 * lift
        let shadowY: CGFloat = 2 + 6 * lift
        let detailOpacity: CGFloat
        let previewOpacity: CGFloat
        if libraryStaggeredFade {
            if isShrink {
                detailOpacity = StandardEdgeSwipe.AddToIdeasMotion.morphLibraryShrinkStaggeredDetailOpacity(progress: p)
                previewOpacity = StandardEdgeSwipe.AddToIdeasMotion.morphLibraryShrinkStaggeredListPreviewOpacity(progress: p)
            } else {
                detailOpacity = StandardEdgeSwipe.AddToIdeasMotion.morphLibraryExpandStaggeredDetailOpacity(progress: p)
                previewOpacity = StandardEdgeSwipe.AddToIdeasMotion.morphLibraryExpandStaggeredListPreviewOpacity(progress: p)
            }
        } else {
            detailOpacity = isShrink
                ? StandardEdgeSwipe.AddToIdeasMotion.morphAddIdeaDetailOpacity(progress: p)
                : StandardEdgeSwipe.AddToIdeasMotion.morphExpandDetailOpacity(progress: p)
            previewOpacity = isShrink
                ? StandardEdgeSwipe.AddToIdeasMotion.morphAddIdeaListPreviewOpacity(progress: p)
                : StandardEdgeSwipe.AddToIdeasMotion.morphExpandListPreviewOpacity(progress: p)
        }

        return ZStack {
            EurekaColor.neutral100

            detail()
                .frame(width: layoutW, height: layoutH)
                .scaleEffect(uniformScale, anchor: .center)
                .frame(width: w, height: h)
                .opacity(detailOpacity)

            preview()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .opacity(previewOpacity)
        }
        .frame(width: w, height: h)
        .clipShape(RoundedRectangle(cornerRadius: corner))
        .overlay(
            RoundedRectangle(cornerRadius: corner)
                .stroke(Color.primary.opacity(0.07 * lift), lineWidth: 1)
        )
        .shadow(color: .black.opacity(shadowOpacity), radius: shadowRadius, x: 0, y: shadowY)
        .position(x: x + w / 2, y: y + h / 2)
    }

    @ViewBuilder
    private func addToIdeasExplicitShrinkWrap<Detail: View, Preview: View>(
        progress: CGFloat,
        from shrinkFrom: CGRect,
        to shrinkTo: CGRect,
        @ViewBuilder detail: () -> Detail,
        @ViewBuilder preview: () -> Preview
    ) -> some View {
        ideaCardMorphWrap(
            progress: progress,
            from: shrinkFrom,
            to: shrinkTo,
            isShrink: true,
            libraryStaggeredFade: true,
            detail: detail,
            preview: preview
        )
    }

    @ViewBuilder
    private func synthesisOverlayContent(
        fullGlobal: CGRect,
        shellSafeArea: EdgeInsets
    ) -> some View {
        if synthesisOverlayShowsDetail, let project = synthesizedProject {
            let shrinkOn = backDropInFlight && listRowHiddenProjectID == project.id

            let detailBlock = IdeaDetailView(
                project: project,
                cameFromSynthesis: true,
                onViewLibrary: nil,
                onBackToDrawer: nil,
                onAddToDrawer: { addDraftProjectToDrawer(project) },
                onDiscardUnsavedDetail: { dismissSynthesisResultOverlay() },
                shellSafeAreaInsets: shellSafeArea
            )
            .environmentObject(ideaStore)
            .id(project.id)
            .allowsHitTesting(!shrinkOn)

            let detailShell = ZStack {
                EurekaColor.neutral100
                    .ignoresSafeArea(.all)
                detailBlock
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Group {
                if shrinkOn {
                    addToIdeasExplicitShrinkWrap(
                        progress: backDropProgress,
                        from: backDropFromFrame,
                        to: backDropToFrame
                    ) {
                        detailShell
                    } preview: {
                        AddToIdeasRowPreviewView(
                            project: project,
                            contentWidth: max(backDropToFrame.width, 1)
                        )
                    }
                } else {
                    detailShell
                }
            }
            .opacity(synthesisExpandContentOpacity)
            .task(id: project.id.uuidString) {
                synthesisOverlayFullGlobalFrame = fullGlobal
            }
        } else {
            synthesisExpandLoadingChrome(fullGlobal: fullGlobal, shellSafeArea: shellSafeArea)
        }
    }

    /// Thumb lerp + dim scrim + inline loading row until `synthesisOverlayShowsDetail` becomes true.
    private func synthesisExpandLoadingChrome(fullGlobal: CGRect, shellSafeArea: EdgeInsets) -> some View {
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
        let contentTopInset = shellSafeArea.top + EurekaSpacing.screenHeaderTopInset
        /// Aligns with ``IdeaDetailView`` draft column: Cancel row (`touchTarget`) + `lg` gap, then center-match the title style.
        let loadingRowTitleCenterOffset = max(
            0,
            (EurekaTypography.header01.lineHeight - EurekaTypography.body.lineHeight) / 2
        )
        let loadingRowTop = contentTopInset + EurekaSize.touchTarget + EurekaSpacing.lg + loadingRowTitleCenterOffset

        return ZStack {
            EurekaColor.neutral600.opacity(0.3)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea(.all)

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: corner)
                    .fill(EurekaColor.neutral100)
                    .overlay(
                        RoundedRectangle(cornerRadius: corner)
                            .stroke(EurekaColor.neutral600, lineWidth: EurekaStrokeWidth.md)
                    )
                    .shadow(color: .black.opacity(expandShadowOpacity), radius: expandShadowRadius, x: 0, y: expandShadowY)

                SynthesisInlineLoadingRow()
                    .padding(.leading, EurekaSpacing.md)
                    .padding(.top, loadingRowTop)
                    .opacity(loadingReveal)
                    .allowsHitTesting(false)
            }
            .frame(width: w, height: h)
            .clipShape(RoundedRectangle(cornerRadius: corner))
            .position(x: x + w / 2, y: y + h / 2)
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
        .animation(.easeInOut(duration: 0.25), value: homeErrorBlocksVoiceCaptureTap)
    }

    /// Drawer + fixed trailing slot so the discard control does not move the bar when it appears.
    @ViewBuilder
    private var homeTopChrome: some View {
        HStack(alignment: .center) {
            EurekaIconButton(
                icon: .menu,
                accessibilityLabel: "Open ideas drawer",
                iconFrameAlignment: .leading,
                action: {
                    withAnimation(StandardEdgeSwipe.snapAnimation) {
                        drawerOffset = 0
                    }
                }
            )
            .padding(.leading, EurekaSpacing.md)

            Spacer()

            ZStack {
                Color.clear
                    .frame(width: EurekaSize.touchTarget, height: EurekaSize.touchTarget)
                if !speechManager.transcript.isEmpty {
                    EurekaCancelIconButton(
                        accessibilityLabel: "Discard draft",
                        iconFrameAlignment: .trailing,
                        action: {
                            synthesisSessionID = UUID()
                            dismissSynthesisResultOverlay()
                            isSynthesizing = false
                            discardTranscriptDraft()
                            synthesisError = nil
                        }
                    )
                }
            }
            .padding(.trailing, EurekaSpacing.md)
        }
        .frame(maxWidth: .infinity)
        .background(EurekaSemanticColor.background)
        .padding(.vertical, EurekaSpacing.sm)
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

    /// While any blocking error UI is visible, the orb / full-screen tap must not start, stop, or resume recording.
    private var homeErrorBlocksVoiceCaptureTap: Bool {
        synthesisError != nil
            || speechManager.recordingInterruptionKind != nil
            || speechManager.errorMessage != nil
            || (!speechManager.isSpeechRecognitionAvailable && !dismissedSpeechRecognitionUnavailable)
    }

    private var showsHomeTapHint: Bool {
        !homeErrorBlocksVoiceCaptureTap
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
            if isSynthesizing, !synthesisExpandActive {
                Text("Synthesizing your idea…")
                    .eurekaText(EurekaTypography.label, color: EurekaSemanticColor.textSecondary)
            } else if synthesisError != nil {
                EurekaErrorActionStack(
                    primaryTitle: "Regenerate",
                    primaryAction: {
                        synthesisError = nil
                        handleSlideSynthesizeCommit(thumbFrame: .zero)
                    },
                    secondaryTitle: "Save raw notes",
                    secondaryAction: {
                        saveRawNotesAndNavigate()
                        synthesisError = nil
                    }
                )
                .transition(.opacity)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: synthesisError != nil)
            } else if let kind = speechManager.recordingInterruptionKind {
                recordingInterruptionBottomActions(for: kind)
                    .transition(.opacity)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: speechManager.recordingInterruptionKind)
            } else if !speechManager.transcript.isEmpty {
                // Fixed-height band so the hero does not jump when the slider appears (idle+transcript vs recording).
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: EurekaSpacing.xs + EurekaSize.sliderHeight)
                    .overlay(alignment: .bottom) {
                        if !speechManager.isRecording {
                            EurekaSlideAction(title: "Save", onComplete: { thumbFrame in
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
                            EurekaCancelIconButton(
                                accessibilityLabel: "Dismiss message",
                                iconFrameAlignment: .trailing,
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
                            EurekaCancelIconButton(
                                accessibilityLabel: "Dismiss message",
                                iconFrameAlignment: .trailing,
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
                Group {
                    if homeErrorBlocksVoiceCaptureTap {
                        Color.clear
                            .contentShape(Rectangle())
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        Color.clear
                            .contentShape(Rectangle())
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .onTapGesture {
                                Task { await handleTap() }
                            }
                    }
                }

                VStack(spacing: Self.homeHeroOrbTranscriptGap) {
                    ZStack {
                        Group {
                            if homeErrorBlocksVoiceCaptureTap {
                                Color.clear
                                    .frame(width: homeOrbLayoutSlot, height: homeOrbLayoutSlot)
                                    .contentShape(Rectangle())
                            } else {
                                Color.clear
                                    .frame(width: homeOrbLayoutSlot, height: homeOrbLayoutSlot)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        Task { await handleTap() }
                                    }
                            }
                        }

                        OrbView(
                            state: orbVisualState,
                            voiceLevel: speechManager.voiceLevel,
                            layoutSlot: homeOrbLayoutSlot,
                            idleOrbSize: 180,
                            listeningOrbSize: homeListeningOrbDiameter
                        )
                        .scaleEffect(orbEntranceScale)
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
        .onChange(of: synthesisError) { _, newValue in
            if newValue != nil {
                speechManager.stopRecording()
            }
        }
        .onChange(of: speechManager.recordingInterruptionKind) { _, newValue in
            if newValue != nil {
                speechManager.stopRecording()
            }
        }
        .onChange(of: speechManager.errorMessage) { _, newValue in
            if newValue != nil {
                speechManager.stopRecording()
            }
        }
        .onChange(of: speechManager.isSpeechRecognitionAvailable) { _, available in
            if available {
                dismissedSpeechRecognitionUnavailable = false
            }
        }
        .onChange(of: launchHandoffToken) { _, newToken in
            guard let id = newToken, id != handledLaunchHandoffID else { return }
            handledLaunchHandoffID = id
            playOrbElasticEntrance()
        }
    }

    private func playOrbElasticEntrance() {
        if reduceMotion {
            orbEntranceScale = 1
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.55)
            return
        }
        /// Peak scale (~128%) then elastic settle to 1.0; total motion 450ms.
        let peakScale: CGFloat = 1.28
        let growDuration: TimeInterval = 0.27
        let settleDuration: TimeInterval = 0.18

        orbEntranceScale = 0
        let bump = UIImpactFeedbackGenerator(style: .light)
        bump.prepare()
        bump.impactOccurred()

        withAnimation(.timingCurve(0.22, 0.92, 0.36, 1.0, duration: growDuration)) {
            orbEntranceScale = peakScale
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(growDuration * 1000)))
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.62)
            withAnimation(.timingCurve(0.34, 1.22, 0.64, 1.0, duration: settleDuration)) {
                orbEntranceScale = 1
            }
            try? await Task.sleep(for: .milliseconds(Int(settleDuration * 1000)))
            if #available(iOS 17.0, *) {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            } else {
                UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.45)
            }
        }
    }

    private func handleTap() async {
        guard !isProcessingTap else { return }
        isProcessingTap = true
        defer { isProcessingTap = false }

        if speechManager.isRecording {
            speechManager.stopRecording()
            // Brief delay so a final recognition callback can land before we read merged transcript.
            try? await Task.sleep(for: .milliseconds(200))
            if !speechManager.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                flushDraftToDisk()
            } else {
                // Empty take is normal (e.g. tap record to think, then stop)—do not show a mic/audio warning.
                speechManager.errorMessage = nil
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
        cancelSynthesisRevealWaitTask()
        synthesisLoadingStartedAt = Date()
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

    private func commitSynthesizedProjectAfterMinimumLoad(_ project: IdeaProject, sessionID: UUID) {
        guard synthesisSessionID == sessionID else { return }
        discardTranscriptDraft()
        if reduceMotion {
            synthesizedProject = project
            isSynthesizing = false
            return
        }
        let start = synthesisLoadingStartedAt ?? Date()
        let elapsed = Date().timeIntervalSince(start)
        let remaining = Self.synthesisMinimumLoadingDuration - elapsed
        if remaining <= 0.05 {
            withAnimation(.easeInOut(duration: 0.22)) {
                synthesizedProject = project
                isSynthesizing = false
            }
        } else {
            cancelSynthesisRevealWaitTask()
            synthesisRevealWaitTask = Task { @MainActor in
                let nanos = UInt64(remaining * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanos)
                guard !Task.isCancelled else { return }
                guard synthesisSessionID == sessionID else { return }
                withAnimation(.easeInOut(duration: 0.22)) {
                    synthesizedProject = project
                    isSynthesizing = false
                }
                synthesisRevealWaitTask = nil
            }
        }
    }

    private func synthesizeForSession(sessionID: UUID) async {
        let transcript = await MainActor.run { speechManager.transcript }

        do {
            let result = try await SynthesisService.synthesize(transcript: transcript)
            await MainActor.run {
                guard synthesisSessionID == sessionID else { return }
                let project = ideaStore.makeProject(fromSynthesisResult: result)
                commitSynthesizedProjectAfterMinimumLoad(project, sessionID: sessionID)
            }
        } catch {
            await MainActor.run {
                guard synthesisSessionID == sessionID else { return }
                cancelSynthesisRevealWaitTask()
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
        cancelSynthesisRevealWaitTask()
        synthesisLoadingStartedAt = nil
        synthesisExpandActive = false
        synthesisExpandProgress = 0
        synthesisExpandContentOpacity = 1
        synthesisExpandFromFrame = .zero
    }

    private func saveRawNotesAndNavigate() {
        let transcript = speechManager.transcript
        let project = ideaStore.makeProjectFromRawNotes(transcript: transcript)
        synthesisError = nil
        discardTranscriptDraft()
        synthesizedProject = project
        synthesisExpandFromFrame = .zero
        synthesisExpandContentOpacity = 1
        synthesisExpandProgress = 1
        synthesisExpandActive = true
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

/// List-row chrome for the morph flight (fades in after Add Idea content reaches opacity 0). Laid out at **list width** and centered by the parent — never non-uniformly scaled.
private struct AddToIdeasRowPreviewView: View {
    let project: IdeaProject
    /// Matches the measured first-row width so title/summary/date match the real list row.
    var contentWidth: CGFloat

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .none
        return f
    }()

    var body: some View {
        EurekaListRowLabelContent(
            title: project.title,
            dateText: Self.dateFormatter.string(from: project.lastUpdated),
            summary: project.summary
        )
        .modifier(EurekaListRowChrome(isPressed: false))
        .frame(width: max(contentWidth, 1), alignment: .leading)
    }
}

#Preview {
    NavigationStack {
        HomeView()
            .environmentObject(IdeaStore())
            .environment(\.eurekaLaunchHandoffToken, UUID())
    }
}
