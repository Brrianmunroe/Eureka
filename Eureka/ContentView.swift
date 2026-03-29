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

            NavigationStack {
                HomeView()
                    .environmentObject(ideaStore)
            }

            if let error = ideaStore.saveError {
                VStack(spacing: 8) {
                    Text(error)
                        .eurekaText(EurekaTypography.label, color: EurekaSemanticColor.textPrimary)
                        .multilineTextAlignment(.center)
                    EurekaButton(title: "Retry", action: {
                        ideaStore.retrySave()
                    })
                    .frame(maxWidth: 220)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(EurekaSemanticColor.surface)
                .clipShape(RoundedRectangle(cornerRadius: EurekaRadius.md))
                .padding(.horizontal)
                .padding(.top, 8)
            }
        }
    }
}

#Preview {
    ContentView()
}
