//
//  DrawerView.swift
//  Eureka
//

import SwiftUI
import UIKit

struct DrawerView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var ideaStore: IdeaStore
    @Binding var searchText: String
    var onClose: () -> Void
    var onSelectIdea: (IdeaProject) -> Void
    /// Hides a row without removing layout space (e.g. during add-to-drawer flight so only the flying card shows).
    var hiddenListRowProjectID: UUID? = nil
    /// Opacity for title / summary / date on this row when it matches ``libraryRowLabelFadeProjectID``.
    var libraryRowLabelFadeProjectID: UUID? = nil
    var libraryRowLabelOpacity: CGFloat = 1
    /// Blocks row tap while an open is in flight (before ``libraryOverlayProject`` is set).
    var libraryRowOpeningLockProjectID: UUID? = nil
    /// Blocks row tap while the idea overlay is showing for that project.
    var libraryOverlaySelectedProjectID: UUID? = nil
    /// When this changes (e.g. new UUID), scroll the ideas list so the first row is visible (Add-to-Ideas choreography).
    var scrollListToTopToken: UUID? = nil
    /// Scroll the list so the row for this project id is visible (library morph).
    @Binding var scrollToProjectID: UUID?
    /// Latest visible row frames plus the first row’s rect (single callback so the shell can debounce once per tick).
    var onDrawerMeasurementChange: ([UUID: CGRect], CGRect?) -> Void = { _, _ in }
    /// When the list body is replaced (e.g. no search matches), preferences stop — clear the shell’s top-row rect.
    var onDrawerTopRowClear: () -> Void = {}

    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter
    }()

    private var filteredProjects: [IdeaProject] {
        let trimmed = searchText.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return ideaStore.projects }
        return ideaStore.projects.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed) ||
                $0.summary.localizedCaseInsensitiveContains(trimmed)
        }
    }

    private static func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    /// Centered title with close control on the trailing edge (optical center).
    /// Keyboard dismiss tap is on the bar only — do not use a bare `Color.clear` in the `ZStack` (it can expand and steal vertical space).
    private var drawerHeader: some View {
        ZStack {
            Text("Ideas")
                .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)
                .frame(maxWidth: .infinity)
                .allowsHitTesting(false)
            HStack {
                Spacer(minLength: 0)
                EurekaIconButton(
                    icon: .arrowRight,
                    accessibilityLabel: "Close ideas drawer",
                    iconFrameAlignment: .trailing,
                    action: onClose
                )
                .padding(.trailing, EurekaSpacing.md)
            }
        }
        .padding(.vertical, EurekaSpacing.sm)
        .contentShape(Rectangle())
        .onTapGesture { Self.dismissKeyboard() }
    }

    @ViewBuilder
    private func listRowView(project: IdeaProject) -> some View {
        let labelOpacity: CGFloat = libraryRowLabelFadeProjectID == project.id ? libraryRowLabelOpacity : 1
        let selectionBlocked =
            libraryRowOpeningLockProjectID == project.id || libraryOverlaySelectedProjectID == project.id
        EurekaListRow(
            title: project.title,
            dateText: dateFormatter.string(from: project.lastUpdated),
            summary: project.summary,
            isPressed: false,
            labelOpacity: labelOpacity,
            action: {
                onSelectIdea(project)
            }
        )
        .opacity(hiddenListRowProjectID == project.id ? 0 : 1)
        .allowsHitTesting(hiddenListRowProjectID != project.id && !selectionBlocked)
        .background {
            GeometryReader { geo in
                Color.clear.preference(
                    key: DrawerRowFramesPreferenceKey.self,
                    value: [project.id: geo.frame(in: .global)]
                )
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                ideaStore.deleteProject(project)
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(Color(uiColor: .systemRed))
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    @ViewBuilder
    private var drawerMainContent: some View {
        if let loadError = ideaStore.loadError {
            VStack(alignment: .center, spacing: 12) {
                Text(loadError)
                    .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textSecondary)
                    .multilineTextAlignment(.center)
                Button("Retry") {
                    ideaStore.retryLoad()
                }
                .font(EurekaTypography.body.font)
                .foregroundStyle(EurekaColor.primary400)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, EurekaSpacing.md)
            .padding(.vertical, EurekaSpacing.xl)
        } else if ideaStore.projects.isEmpty {
            VStack(alignment: .center, spacing: 8) {
                Text("No ideas yet")
                    .eurekaText(EurekaTypography.header02, color: EurekaSemanticColor.textPrimary)
                Text("Start a new idea from the Home screen.")
                    .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, EurekaSpacing.md)
            .padding(.vertical, EurekaSpacing.xl)
            .contentShape(Rectangle())
            .onTapGesture { Self.dismissKeyboard() }
        } else if !searchText.trimmingCharacters(in: .whitespaces).isEmpty && filteredProjects.isEmpty {
            VStack(alignment: .center, spacing: 12) {
                Text("No ideas match your search. Try different keywords.")
                    .eurekaText(EurekaTypography.body, color: EurekaSemanticColor.textSecondary)
                    .multilineTextAlignment(.center)
                Button("Clear search") {
                    searchText = ""
                    Self.dismissKeyboard()
                }
                .font(EurekaTypography.body.font)
                .foregroundStyle(Color.accentColor)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, EurekaSpacing.md)
            .padding(.vertical, EurekaSpacing.xl)
            .contentShape(Rectangle())
            .onTapGesture { Self.dismissKeyboard() }
        } else {
            ScrollViewReader { proxy in
                List {
                    ForEach(filteredProjects) { project in
                        listRowView(project: project)
                            .id(project.id)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .listRowSeparator(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .contentMargins(.bottom, EurekaSpacing.xl, for: .scrollContent)
                .onPreferenceChange(DrawerRowFramesPreferenceKey.self) { frames in
                    let top = filteredProjects.first.flatMap { frames[$0.id] }
                    onDrawerMeasurementChange(frames, top)
                }
                .onChange(of: scrollListToTopToken) { _, _ in
                    guard scrollListToTopToken != nil, let first = filteredProjects.first else { return }
                    withAnimation(.easeOut(duration: 0.12)) {
                        proxy.scrollTo(first.id, anchor: .top)
                    }
                }
                .onChange(of: scrollToProjectID) { _, newId in
                    guard let id = newId else { return }
                    withAnimation(.easeOut(duration: 0.12)) {
                        proxy.scrollTo(id, anchor: .top)
                    }
                    DispatchQueue.main.async {
                        scrollToProjectID = nil
                    }
                }
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: EurekaSpacing.lg) {
            drawerHeader
            EurekaSearchField(text: $searchText)
                .padding(.horizontal, EurekaSpacing.md)
            drawerMainContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(EurekaSemanticColor.background)
        .overlay {
            if ideaStore.deleteError != nil {
                EurekaOrbErrorView(
                    message: "We couldn't delete this idea.\nPlease try again.",
                    primaryTitle: "Retry",
                    primaryAction: { ideaStore.clearDeleteError() },
                    secondaryTitle: "Cancel",
                    secondaryAction: { ideaStore.clearDeleteError() }
                )
                .transition(.opacity)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: ideaStore.deleteError != nil)
            }
        }
        .onChange(of: filteredProjects.first?.id) { _, _ in
            if filteredProjects.isEmpty {
                onDrawerTopRowClear()
            }
        }
    }
}

private struct DrawerRowFramesPreferenceKey: PreferenceKey {
    static var defaultValue: [UUID: CGRect] { [:] }
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

#Preview {
    DrawerView(
        searchText: .constant(""),
        onClose: {},
        onSelectIdea: { _ in },
        scrollToProjectID: .constant(nil)
    )
    .environmentObject(IdeaStore())
}
