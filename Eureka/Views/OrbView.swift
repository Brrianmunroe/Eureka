//
//  OrbView.swift
//  Eureka
//

import SwiftUI

enum OrbVisualState: Equatable {
    case idle
    case listening
}

struct OrbView: View {
    var state: OrbVisualState = .idle
    var voiceLevel: CGFloat = 0
    var size: CGFloat = 160

    private var isListening: Bool { state == .listening }
    private static let listeningAnimation = Animation.easeInOut(duration: 0.6).repeatForever(autoreverses: true)

    var body: some View {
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
            .scaleEffect(fallbackScale)
            .animation(isListening ? Self.listeningAnimation : .default, value: isListening)
            .animation(.easeOut(duration: 0.12), value: voiceLevel)
    }

    private var fallbackScale: CGFloat {
        guard isListening else { return 1.0 }
        let normalized = min(max(voiceLevel / 100, 0), 1)
        return 1.02 + (0.08 * normalized)
    }
}

#Preview("Listening") {
    ZStack {
        Color(uiColor: .systemBackground).ignoresSafeArea()
        OrbView(state: .listening, voiceLevel: 68)
    }
}

#Preview("Idle") {
    ZStack {
        Color(uiColor: .systemBackground).ignoresSafeArea()
        OrbView(state: .idle, voiceLevel: 0)
    }
}
