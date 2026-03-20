import SwiftUI

struct IdeaLibraryView: View {
    @EnvironmentObject private var ideaStore: IdeaStore

    var body: some View {
        List {
            if ideaStore.projects.isEmpty {
                Section {
                    VStack(alignment: .center, spacing: 8) {
                        Text("No ideas yet")
                            .font(.headline)
                        Text("Start a new idea from the Home screen.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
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
                                    .font(.headline)
                                Text(project.summary)
                                    .font(.subheadline)
                                    .lineLimit(2)
                                    .foregroundStyle(.secondary)
                                Text(project.lastUpdated, style: .relative)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
        }
        .navigationTitle("Ideas")
    }
}

#Preview {
    NavigationStack {
        IdeaLibraryView()
            .environmentObject(IdeaStore())
    }
}

