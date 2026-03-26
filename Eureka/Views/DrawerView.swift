//
//  DrawerView.swift
//  Eureka
//

import SwiftUI

struct DrawerView: View {
    @EnvironmentObject private var ideaStore: IdeaStore
    @State private var searchText = ""
    var onClose: () -> Void
    var onSelectIdea: (IdeaProject) -> Void
    var highlightedProjectID: UUID? = nil
    var preparingIncomingInsert = false
    var onTopRowFrameChange: (CGRect?) -> Void = { _ in }

    private var filteredProjects: [IdeaProject] {
        let trimmed = searchText.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return ideaStore.projects }
        return ideaStore.projects.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed) ||
            $0.summary.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Ideas")
                    .font(.headline)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "chevron.right")
                        .font(.title2)
                }
                .padding()
            }
            .padding(.vertical, 8)

            TextField("Search", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal)

            if let loadError = ideaStore.loadError {
                VStack(alignment: .center, spacing: 12) {
                    Text(loadError)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Retry") {
                        ideaStore.retryLoad()
                    }
                    .font(.subheadline)
                    .foregroundStyle(Color.accentColor)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 40)
            } else if ideaStore.projects.isEmpty {
                VStack(alignment: .center, spacing: 8) {
                    Text("No ideas yet")
                        .font(.headline)
                    Text("Start a new idea from the Home screen.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 40)
            } else if !searchText.trimmingCharacters(in: .whitespaces).isEmpty && filteredProjects.isEmpty {
                VStack(alignment: .center, spacing: 12) {
                    Text("No ideas match your search. Try different keywords.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Clear search") {
                        searchText = ""
                    }
                    .font(.subheadline)
                    .foregroundStyle(Color.accentColor)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 40)
            } else {
                List {
                    ForEach(Array(filteredProjects.enumerated()), id: \.element.id) { index, project in
                        Button {
                            onSelectIdea(project)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(project.title)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text(project.summary)
                                    .font(.subheadline)
                                    .lineLimit(2)
                                    .foregroundStyle(.secondary)
                                Text(project.lastUpdated, style: .relative)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .offset(y: preparingIncomingInsert ? StandardEdgeSwipe.BackDropMetrics.preInsertShiftYOffset : 0)
                            .scaleEffect(highlightedProjectID == project.id ? 1.02 : 1)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(Color.accentColor.opacity(highlightedProjectID == project.id ? 0.14 : 0))
                            )
                            .animation(StandardEdgeSwipe.backDropRowPulseAnimation, value: highlightedProjectID == project.id)
                            .animation(StandardEdgeSwipe.backDropReducedMotionAnimation, value: preparingIncomingInsert)
                            .background(
                                Group {
                                    if index == 0 {
                                        GeometryReader { geo in
                                            Color.clear
                                                .preference(
                                                    key: DrawerTopRowFramePreferenceKey.self,
                                                    value: geo.frame(in: .global)
                                                )
                                        }
                                    }
                                }
                            )
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                ideaStore.deleteProject(project)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .onPreferenceChange(DrawerTopRowFramePreferenceKey.self) { newFrame in
                    onTopRowFrameChange(newFrame)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .secondarySystemBackground))
        .alert("Delete Failed", isPresented: Binding(
            get: { ideaStore.deleteError != nil },
            set: { if !$0 { ideaStore.clearDeleteError() } }
        )) {
            Button("Retry") {
                ideaStore.clearDeleteError()
            }
            Button("Cancel", role: .cancel) {
                ideaStore.clearDeleteError()
            }
        } message: {
            Text("We couldn't delete this idea. Please try again.")
        }
        .onChange(of: filteredProjects.first?.id) { _, _ in
            if filteredProjects.isEmpty {
                onTopRowFrameChange(nil)
            }
        }
    }
}

private struct DrawerTopRowFramePreferenceKey: PreferenceKey {
    static var defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        value = nextValue() ?? value
    }
}

#Preview {
    DrawerView(onClose: {}, onSelectIdea: { _ in })
        .environmentObject(IdeaStore())
}
