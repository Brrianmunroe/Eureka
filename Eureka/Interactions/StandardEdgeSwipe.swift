//
//  StandardEdgeSwipe.swift
//  Eureka — shared edge-swipe metrics, spring, and snap math (drawer + interactive pop).
//

import SwiftUI
import UIKit

enum StandardEdgeSwipe {
    enum Metrics {
        /// Hit strip width at screen bezels (points).
        static let edgeWidth: CGFloat = 20
        /// Fraction of width the finger must travel to commit (same idea for drawer and detail pop).
        static let snapTravelFraction: CGFloat = 0.40
        static let dragDeadzone: CGFloat = 5
        static let velocityNudge: CGFloat = 0.22
        /// Treat as “no horizontal intent” for snap.
        static let tinyTranslation: CGFloat = 2
    }

    /// Add-to-Ideas morph: instant drawer under overlay, measure row, ease-out morph (lerping shell + uniform detail scale + row preview fade).
    enum AddToIdeasMetrics {
        /// After instant drawer open (optional; 0 = rely on `Task.yield` only for ~300ms end-to-end budget).
        static let drawerOpenSettleBeforeMeasureMs: UInt64 = 0
        /// Layout yield before reading `topDrawerRowFrame` (0 = yield-only).
        static let layoutYieldBeforeShrinkMs: UInt64 = 0
        /// Pause after morph `backDropProgress` starts before overlay teardown (≥ morph duration in seconds).
        static let explicitShrinkSettleMs: UInt64 = 300
        /// Short sleep between acquire attempts for first-row global frame.
        static let topRowFrameAcquireSleepMs: UInt64 = 12
        /// Max passes when waiting for a stable `topDrawerRowFrame` (tight budget).
        static let topRowFrameAcquireMaxPasses: Int = 4
    }

    /// Add-to-Ideas polish (dim, corner morph, morph content timing, Reduce Motion).
    enum AddToIdeasMotion {
        static let flightCornerStart: CGFloat = 16
        static let flightCornerEnd: CGFloat = 2
        static let reduceMotionCrossfadeMs: UInt64 = 300

        /// Normalized morph progress ``p`` (0…1): Add Idea UI stays at full opacity until this point.
        static let morphAddIdeaContentFadeStart: CGFloat = 0.1
        /// ``p`` at which Add Idea content reaches opacity 0; list-row preview begins fading in immediately after.
        static let morphAddIdeaContentFadeOutEnd: CGFloat = 0.5
        /// ``p`` at which list-row preview reaches opacity 1 (10% of morph remaining after this).
        static let morphListPreviewFadeInComplete: CGFloat = 0.9

        /// Opacity of the full Add Idea sheet during the shrink morph.
        static func morphAddIdeaDetailOpacity(progress p: CGFloat) -> CGFloat {
            let clamped = min(1, max(0, p))
            let t0 = morphAddIdeaContentFadeStart
            let t1 = morphAddIdeaContentFadeOutEnd
            if clamped < t0 { return 1 }
            if clamped >= t1 { return 0 }
            return 1 - (clamped - t0) / (t1 - t0)
        }

        /// Opacity of the list-row-shaped preview (0 until Add Idea content has fully faded).
        static func morphAddIdeaListPreviewOpacity(progress p: CGFloat) -> CGFloat {
            let clamped = min(1, max(0, p))
            let t0 = morphAddIdeaContentFadeOutEnd
            let t1 = morphListPreviewFadeInComplete
            if clamped < t0 { return 0 }
            if clamped >= t1 { return 1 }
            return (clamped - t0) / (t1 - t0)
        }

        /// Library row → full detail (inverse timing of shrink).
        static func morphExpandDetailOpacity(progress p: CGFloat) -> CGFloat {
            morphAddIdeaDetailOpacity(progress: 1 - p)
        }

        /// Library row → full detail: row preview fades out as detail fades in.
        static func morphExpandListPreviewOpacity(progress p: CGFloat) -> CGFloat {
            morphAddIdeaListPreviewOpacity(progress: 1 - p)
        }

        /// Library shrink: detail out then row preview in (fraction of morph progress).
        static let libraryMorphStaggerPhase: CGFloat = 0.2

        /// Drawer list row: title / summary / date fade out on tap (wall time).
        static let libraryListRowLabelFadeOutDuration: TimeInterval = 0.18

        /// Library expand: morph progress (0…1) stays neutral100-only until this; then idea detail fades in for the rest of the ease-out.
        static let libraryExpandNeutralPlateEndProgress: CGFloat = 0.16

        static func morphLibraryExpandStaggeredDetailOpacity(progress p: CGFloat) -> CGFloat {
            let clamped = min(1, max(0, p))
            let t0 = libraryExpandNeutralPlateEndProgress
            if clamped <= t0 { return 0 }
            let u = (clamped - t0) / max(1 - t0, 0.001)
            // Ease-in so copy appears to “land” as the shell finishes growing.
            let eased = u * u * (3 - 2 * u)
            return min(1, max(0, eased))
        }

        /// No list-row text inside the flying card on expand — brief neutral plate, then detail only.
        static func morphLibraryExpandStaggeredListPreviewOpacity(progress _: CGFloat) -> CGFloat {
            0
        }

        /// Shrink: detail out in first ``libraryMorphStaggerPhase``, then row preview fades in.
        static func morphLibraryShrinkStaggeredDetailOpacity(progress p: CGFloat) -> CGFloat {
            let clamped = min(1, max(0, p))
            if clamped >= libraryMorphStaggerPhase { return 0 }
            return 1 - clamped / libraryMorphStaggerPhase
        }

        static func morphLibraryShrinkStaggeredListPreviewOpacity(progress p: CGFloat) -> CGFloat {
            let clamped = min(1, max(0, p))
            if clamped < libraryMorphStaggerPhase { return 0 }
            let u = (clamped - libraryMorphStaggerPhase) / (1 - libraryMorphStaggerPhase)
            return min(1, max(0, u))
        }

        /// Seconds; keep in sync with ``addToIdeasExplicitShrinkAnimation`` and ``AddToIdeasMetrics.explicitShrinkSettleMs``.
        static let addToIdeasMorphEaseOutDuration: TimeInterval = 0.29
    }

    /// Spring used when snapping drawer or interactive pop.
    static var snapAnimation: Animation {
        .spring(response: 0.40, dampingFraction: 0.88)
    }

    static var backDropReducedMotionAnimation: Animation {
        .easeOut(duration: 0.2)
    }

    /// Morph overlay → row: lerp + content crossfade; ease-out into final position (~300ms end-to-end with shell timings).
    static var addToIdeasExplicitShrinkAnimation: Animation {
        .easeOut(duration: AddToIdeasMotion.addToIdeasMorphEaseOutDuration)
    }

    /// Drawer offset lives in `[-W, 0]`: `0` = drawer covering, `-W` = showing home.
    static func nearestDrawerEndpoint(width W: CGFloat, currentOffset: CGFloat) -> CGFloat {
        let distOpen = abs(currentOffset)
        let distClosed = abs(currentOffset + W)
        return distOpen <= distClosed ? 0 : -W
    }

    static func snapDrawerTarget(
        width W: CGFloat,
        translation tx: CGFloat,
        currentOffset: CGFloat,
        gesture: DragGesture.Value
    ) -> CGFloat {
        let f = Metrics.snapTravelFraction
        let openLine = -W * (1 - f)
        let closeLine = -f * W
        let velocity = gesture.predictedEndTranslation.width - tx
        let decisive = currentOffset + velocity * Metrics.velocityNudge

        if abs(tx) < Metrics.tinyTranslation {
            return nearestDrawerEndpoint(width: W, currentOffset: currentOffset)
        }
        if tx < 0 {
            let passed = decisive <= closeLine || tx <= closeLine
            return passed ? -W : 0
        } else {
            let passed = decisive >= openLine || tx >= f * W
            return passed ? 0 : -W
        }
    }

    // MARK: - Overlay slide = drawer math (same gesture feel as home ↔ drawer)

    /// Idea overlay horizontal slide `s ∈ [0, W]` matches drawer offset `s - W` (fully closed drawer ↔ full overlay).
    /// Uses `snapDrawerTarget` so thresholds, velocity nudge, and branches match `drawerEdgeSwipeStrip` exactly.
    static func snapOverlaySlideLikeDrawer(
        width W: CGFloat,
        translation tx: CGFloat,
        currentSlide: CGFloat,
        gesture: DragGesture.Value
    ) -> CGFloat {
        let drawer = snapDrawerTarget(
            width: W,
            translation: tx,
            currentOffset: currentSlide - W,
            gesture: gesture
        )
        return drawer + W
    }

    static func nearestOverlaySlideEndpointLikeDrawer(width W: CGFloat, currentSlide: CGFloat) -> CGFloat {
        nearestDrawerEndpoint(width: W, currentOffset: currentSlide - W) + W
    }

    static func playCommitHaptic() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}
