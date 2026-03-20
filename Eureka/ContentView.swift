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
            NavigationStack {
                HomeView()
                    .environmentObject(ideaStore)
            }

            if let error = ideaStore.saveError {
                VStack(spacing: 8) {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)
                    Button("Retry") {
                        ideaStore.retrySave()
                    }
                    .font(.subheadline)
                    .foregroundStyle(Color.accentColor)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(Color(uiColor: .secondarySystemBackground))
                .padding(.horizontal)
                .padding(.top, 8)
            }
        }
    }
}

#Preview {
    ContentView()
}
