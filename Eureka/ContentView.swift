//
//  ContentView.swift
//  Eureka
//
//  Created by Brian Munroe on 2026-03-16.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var ideaStore = IdeaStore()

    var body: some View {
        ZStack(alignment: .top) {
            EurekaColor.neutral100
                .ignoresSafeArea()

            // No root NavigationStack: Home is a custom shell (drawer/overlays) and unused nav chrome
            // was amplifying iOS scroll-pocket + floating-bar observation noise when focusing search.
            HomeView()
                .environmentObject(ideaStore)

            // App-level load failure — shown when the idea store can't be read on launch.
            if ideaStore.loadError != nil {
                EurekaOrbErrorView(
                    message: "Something went wrong. Please restart the app.",
                    primaryTitle: "OK",
                    primaryAction: { ideaStore.clearLoadError() }
                )
            }

            // App-level save failure — shown when an idea can't be persisted to disk.
            if ideaStore.saveError != nil {
                EurekaOrbErrorView(
                    message: "Your changes couldn't be saved.\nPlease check your connection and try again.",
                    primaryTitle: "Retry",
                    primaryAction: { ideaStore.retrySave() },
                    secondaryTitle: "Cancel",
                    secondaryAction: { ideaStore.clearSaveError() }
                )
            }
        }
    }
}

#Preview {
    ContentView()
}
