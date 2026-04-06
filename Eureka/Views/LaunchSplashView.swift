//
//  LaunchSplashView.swift
//  Eureka
//
//  Animated launch chrome only. Mirrors the static launch composition so the fade handoff
//  looks seamless: neutral100 background, centered orb, centered white wordmark.
//

import SwiftUI

struct LaunchSplashView: View {
    private static let orbDiameter: CGFloat = 369

    var body: some View {
        ZStack {
            EurekaColor.neutral100

            Image("LaunchOrbGraphic")
                .resizable()
                .interpolation(.high)
                .aspectRatio(1, contentMode: .fit)
                .frame(width: Self.orbDiameter, height: Self.orbDiameter)
        }
        .ignoresSafeArea()
    }
}

#Preview {
    LaunchSplashView()
}
