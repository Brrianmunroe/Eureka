//
//  EurekaApp.swift
//  Eureka
//
//  Created by Brian Munroe on 2026-03-16.
//

import SwiftUI

@main
struct EurekaApp: App {
    init() {
        EurekaTypography.configureNavigationBarAppearance()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .tint(EurekaSemanticColor.actionPrimary)
        }
    }
}
