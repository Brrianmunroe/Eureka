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

    enum BackDropMetrics {
        static let preInsertShiftMs: UInt64 = 140
        static let targetAcquireDelayMs: UInt64 = 80
        static let travelDurationMs: UInt64 = 460
        static let rowPulseDurationMs: UInt64 = 520
        static let preInsertShiftYOffset: CGFloat = 18
    }

    /// Spring used when snapping drawer or interactive pop.
    static var snapAnimation: Animation {
        .spring(response: 0.34, dampingFraction: 0.82)
    }

    static var backDropAnimation: Animation {
        .easeIn(duration: 0.46)
    }

    static var backDropReducedMotionAnimation: Animation {
        .easeOut(duration: 0.2)
    }

    static var backDropRowPulseAnimation: Animation {
        .spring(response: 0.28, dampingFraction: 0.7)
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
