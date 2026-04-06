//
//  SynthesisLoadingViews.swift
//  Eureka
//

import SwiftUI

/// SF Symbol fallback when Reduce Motion is on (skip WKWebView motion).
private struct SynthesisMicroLoaderFallback: View {
    var body: some View {
        Image(systemName: "hourglass")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(EurekaSemanticColor.textPrimary)
            .frame(width: 24, height: 24)
    }
}

/// Shimmering “Loading” label; static when Reduce Motion is on.
struct ShimmerLoadingLabel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shimmerPhase: CGFloat = 0

    var body: some View {
        Group {
            if reduceMotion {
                Text("Loading")
                    .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textSecondary)
            } else {
                Text("Loading")
                    .font(EurekaTypography.body.font)
                    .lineSpacing(EurekaTypography.body.lineSpacing)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [
                                EurekaSemanticColor.textSecondary,
                                EurekaSemanticColor.textSecondary.opacity(0.35),
                                EurekaSemanticColor.textSecondary
                            ],
                            startPoint: UnitPoint(x: shimmerPhase - 0.35, y: 0.5),
                            endPoint: UnitPoint(x: shimmerPhase + 0.65, y: 0.5)
                        )
                    )
                    .onAppear {
                        withAnimation(.linear(duration: 1.6).repeatForever(autoreverses: false)) {
                            shimmerPhase = 1
                        }
                    }
            }
        }
    }
}

/// WKWebView lays out larger so the HTML/SVG can draw; UI shows **24×24 pt** via scale + clip.
private enum SynthesisHourglassMetrics {
    static let displaySide: CGFloat = 24
    static let layoutSide: CGFloat = 144
    static var scale: CGFloat { displaySide / layoutSide }
}

/// Chat-style row: bundled hourglass (WKWebView) + 8pt + shimmer “Loading”.
struct SynthesisInlineLoadingRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Group {
                if reduceMotion {
                    SynthesisMicroLoaderFallback()
                } else {
                    HourglassLoader()
                        .frame(width: SynthesisHourglassMetrics.layoutSide, height: SynthesisHourglassMetrics.layoutSide)
                        .scaleEffect(SynthesisHourglassMetrics.scale)
                        .frame(width: SynthesisHourglassMetrics.displaySide, height: SynthesisHourglassMetrics.displaySide)
                        .clipped()
                        .contentShape(Rectangle())
                }
            }
            ShimmerLoadingLabel()
            Spacer(minLength: 0)
        }
    }
}

#if DEBUG
#Preview("SynthesisInlineLoadingRow") {
    SynthesisInlineLoadingRow()
        .padding()
        .background(EurekaColor.neutral100)
}
#endif
