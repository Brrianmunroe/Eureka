//
//  AppRootView.swift
//  Eureka
//
//  `LaunchScreen.storyboard` and `LaunchSplashView` share the same launch composition.
//  `LaunchSplashView` fades out before `ContentView` fades in.
//

import SwiftUI

private enum LaunchIntroTiming {
    /// Minimum time the animated launch chrome stays fully visible.
    static let splashMinimumHold: TimeInterval = 2.0
    static let splashFadeOut: TimeInterval = 0.45
    /// Hold on blank `neutral100` after splash fades, before main UI fades in.
    static let neutralHold: TimeInterval = 0.45
    static let mainFadeIn: TimeInterval = 0.45

    static func sleepSeconds(_ seconds: TimeInterval) async {
        let nanos = UInt64((seconds * 1_000_000_000).rounded(.down))
        try? await Task.sleep(nanoseconds: max(1, nanos))
    }
}

struct AppRootView: View {
    @State private var splashChromeOpacity: CGFloat = 1
    @State private var mainOpacity: CGFloat = 0
    @State private var introComplete = false
    @State private var launchHandoffToken: UUID?

    var body: some View {
        ZStack {
            EurekaColor.neutral100
                .ignoresSafeArea()

            ContentView()
                .opacity(mainOpacity)
                .allowsHitTesting(introComplete)
                .environment(\.eurekaLaunchHandoffToken, launchHandoffToken)

            LaunchSplashView()
                .opacity(splashChromeOpacity)
        }
        .task {
            await LaunchIntroTiming.sleepSeconds(LaunchIntroTiming.splashMinimumHold)
            withAnimation(.easeInOut(duration: LaunchIntroTiming.splashFadeOut)) {
                splashChromeOpacity = 0
            }
            await LaunchIntroTiming.sleepSeconds(LaunchIntroTiming.splashFadeOut)
            await LaunchIntroTiming.sleepSeconds(LaunchIntroTiming.neutralHold)
            withAnimation(.easeInOut(duration: LaunchIntroTiming.mainFadeIn)) {
                mainOpacity = 1
            }
            await LaunchIntroTiming.sleepSeconds(LaunchIntroTiming.mainFadeIn)
            launchHandoffToken = UUID()
            introComplete = true
        }
    }
}

#Preview {
    AppRootView()
}
