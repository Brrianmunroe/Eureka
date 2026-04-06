import SwiftUI

struct IdeaLibraryView: View {
    @EnvironmentObject private var ideaStore: IdeaStore

    var body: some View {
        List {
            if ideaStore.projects.isEmpty {
                Section {
                    VStack(alignment: .center, spacing: 8) {
                        Text("No ideas yet")
                            .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)
                        Text("Start a new idea from the Home screen.")
                            .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                }
            } else {
                Section("Ideas") {
                    ForEach(ideaStore.projects) { project in
                        NavigationLink {
                            IdeaDetailView(project: project)
                                .environmentObject(ideaStore)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(project.title)
                                    .eurekaText(EurekaTypography.header03, color: EurekaSemanticColor.textPrimary)
                                Text(project.summary)
                                    .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textSecondary)
                                    .lineLimit(2)
                                Text(project.lastUpdated, style: .relative)
                                    .eurekaText(EurekaTypography.label, color: EurekaSemanticColor.textSecondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(EurekaSemanticColor.background)
        .navigationTitle("Ideas")
        .toolbarBackground(EurekaSemanticColor.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }
}

#Preview {
    NavigationStack {
        IdeaLibraryView()
            .environmentObject(IdeaStore())
    }
}

