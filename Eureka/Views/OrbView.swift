//
//  OrbView.swift
//  Eureka
//

import SwiftUI
import UIKit

enum OrbVisualState: Equatable {
    case idle
    case listening
    case synthesizing
}

struct OrbView: View {
    var state: OrbVisualState = .idle
    var size: CGFloat = 160

    private var isListening: Bool { state == .listening }

    /// Subtle darker / lighter blues for synthesizing pulse (same family as system blue accents).
    private static let synthesizingBlueDark = UIColor(red: 0.12, green: 0.38, blue: 0.82, alpha: 1)
    private static let synthesizingBlueLight = UIColor(red: 0.22, green: 0.52, blue: 0.96, alpha: 1)

    private static let listeningAnimation = Animation.easeInOut(duration: 0.6).repeatForever(autoreverses: true)
    private static let synthesizingPeriod: TimeInterval = 0.95

    var body: some View {
        Group {
            if state == .synthesizing {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    let angle = t * 2 * .pi / Self.synthesizingPeriod
                    let wave = CGFloat(sin(angle))
                    let phase = CGFloat((wave + 1) / 2)
                    synthesizingOrb(centerBlend: phase, scale: 1.0 + 0.06 * wave)
                }
            } else {
                idleOrListeningOrb
            }
        }
    }

    private var idleOrListeningOrb: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [
                        Color.accentColor.opacity(0.9),
                        Color.accentColor.opacity(0.5),
                        Color.accentColor.opacity(0.2)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: size / 2
                )
            )
            .frame(width: size, height: size)
            .shadow(color: Color.accentColor.opacity(0.4), radius: isListening ? 24 : 16)
            .scaleEffect(isListening ? 1.05 : 1.0)
            .animation(isListening ? Self.listeningAnimation : .default, value: isListening)
    }

    private func synthesizingOrb(centerBlend: CGFloat, scale: CGFloat) -> some View {
        let c0 = Color(uiColor: lerp(Self.synthesizingBlueDark, Self.synthesizingBlueLight, centerBlend))
        let c1 = Color(uiColor: lerp(Self.synthesizingBlueDark, Self.synthesizingBlueLight, centerBlend * 0.65 + 0.2))
        let c2 = Color(uiColor: lerp(Self.synthesizingBlueDark, Self.synthesizingBlueLight, centerBlend * 0.35 + 0.1))
        return Circle()
            .fill(
                RadialGradient(
                    colors: [
                        c0.opacity(0.92),
                        c1.opacity(0.55),
                        c2.opacity(0.22)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: size / 2
                )
            )
            .frame(width: size, height: size)
            .shadow(color: c0.opacity(0.45), radius: 20 + 6 * centerBlend)
            .scaleEffect(scale)
    }

    private func lerp(_ a: UIColor, _ b: UIColor, _ t: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, bl1: CGFloat = 0, al1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, bl2: CGFloat = 0, al2: CGFloat = 0
        a.getRed(&r1, green: &g1, blue: &bl1, alpha: &al1)
        b.getRed(&r2, green: &g2, blue: &bl2, alpha: &al2)
        return UIColor(
            red: r1 + (r2 - r1) * t,
            green: g1 + (g2 - g1) * t,
            blue: bl1 + (bl2 - bl1) * t,
            alpha: al1 + (al2 - al1) * t
        )
    }
}

#Preview("Listening") {
    ZStack {
        Color(uiColor: .systemBackground).ignoresSafeArea()
        OrbView(state: .listening)
    }
}

#Preview("Synthesizing") {
    ZStack {
        Color(uiColor: .systemBackground).ignoresSafeArea()
        OrbView(state: .synthesizing)
    }
}
