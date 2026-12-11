import SwiftUI
import HomeLogCore

/// Pushed page for a selected system (NavigationStack destination from
/// SystemsPageView) — ported from the old app's `/systems/[id]`: a header
/// (name, description, Edit/Delete — no icon here, unlike the grid cards),
/// a separate Notes card, then
/// an underlined Tasks/Items/Services/Records tab bar with counts, matching
/// the old app's tab styling rather than a native segmented control. (The
/// old app has no Records tab here — those live under its Item/Service
/// detail pages, which this app doesn't have yet — so it's kept as a
/// macOS-only fourth tab for now.) Delete lives here, not on the grid,
/// matching the old app; deleting cascades (removing items/services/tasks
/// under it) and pops back to the grid.
struct SystemDetailPageView: View {
    let systemID: String
    /// Set when arriving via a per-count deep link (e.g. a System card's
    /// "2 tasks" link) — matches the reference's `?tab=items`/`?tab=tasks`/
    /// `?tab=services` query param, which opens the page pre-selected to
    /// that tab instead of always defaulting to Tasks.
    var initialTab: SystemDetailTab?

    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: SystemDetailTab
    @State private var isAddingTask = false
    @State private var isAddingItem = false
    @State private var isAddingService = false
    @State private var isAddingRecord = false

    init(systemID: String, initialTab: SystemDetailTab? = nil) {
        self.systemID = systemID
        self.initialTab = initialTab
        _selectedTab = State(initialValue: initialTab ?? .tasks)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                GlobalSearchBar()
                if let system = selectedSystem {
                    SystemHeaderView(system: system, onBack: { dismiss() }, onDelete: {
                        appModel.deleteSystem(id: system.id)
                        appModel.loadDashboard()
                        dismiss()
                    })

                    if let notes = system.notes, !notes.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Notes")
                                .font(.caption)
                                .foregroundStyle(Theme.textMuted)
                            Text(notes)
                                .font(.callout)
                                .foregroundStyle(Theme.richText)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .cardStyle()
                        // The reference gives the Notes card a distinct
                        // blue-tinted border instead of the plain `.card`
                        // gray (confirmed live) — painted on top of
                        // cardStyle()'s own border since they share the same
                        // geometry.
                        .overlay(
                            RoundedRectangle(cornerRadius: Theme.cornerRadiusCard)
                                .stroke(Theme.notesBorder, lineWidth: 1)
                        )
                        .padding(.bottom, 16)
                    }

                    tabBar
                    Divider().overlay(Theme.borderSubtle)

                    Group {
                        switch selectedTab {
                        case .tasks: TasksListView(isAddingTask: $isAddingTask)
                        case .items: ItemsListView(isAddingItem: $isAddingItem)
                        case .services: ServicesListView(isAddingService: $isAddingService)
                        case .records: RecordsListView(isAddingRecord: $isAddingRecord)
                        }
                    }
                    .padding(.top, 16)
                }
            }
            .pageContentWidth()
            .padding(Theme.spacingModal)
        }
        .background(Theme.background)
        .navigationBarBackButtonHidden(true)
        .onAppear {
            appModel.selectSystem(systemID)
        }
    }

    private var tabBar: some View {
        HStack(spacing: 20) {
            ForEach(SystemDetailTab.allCases, id: \.self) { tab in
                TabBarButton(title: label(for: tab), isSelected: selectedTab == tab) {
                    selectedTab = tab
                }
            }
            Spacer()
        }
    }

    private func label(for tab: SystemDetailTab) -> String {
        switch tab {
        case .tasks: "Tasks (\(appModel.tasks.count { $0.status != "done" }))"
        case .items: "Items (\(appModel.items.count))"
        case .services: "Services (\(appModel.services.count))"
        case .records: "Records (\(appModel.serviceRecords.count))"
        }
    }

    private var selectedSystem: System? {
        appModel.allSystems.first(where: { $0.id == systemID })
    }
}

/// `SystemDetailPageView`'s four tabs. File scope (not private) so
/// `SystemSummaryCard`'s per-count deep links and `SystemsRoute` can both
/// name a specific tab to land on.
enum SystemDetailTab: CaseIterable, Hashable, Sendable {
    case tasks, items, services, records
}

/// Shared with ItemDetailView's Tasks/Records tab bar — same underlined-tab
/// visual pattern the old app uses on both `/systems/[id]` and `/items/[id]`.
struct TabBarButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isSelected ? Theme.accent : Theme.textMuted)
                .padding(.bottom, 9)
                .overlay(alignment: .bottom) {
                    if isSelected {
                        Rectangle().fill(Theme.accent).frame(height: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .pointerCursor()
    }
}

private struct SystemHeaderView: View {
    let system: System
    let onBack: () -> Void
    let onDelete: () -> Void

    @Environment(AppModel.self) private var appModel
    @State private var isEditing = false
    @State private var isShowingDeleteConfirmation = false
    @State private var deletionImpact: SystemDeletionImpact?

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                Button(action: onBack) {
                    Label("Systems", systemImage: "chevron.left")
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .padding(.bottom, 10)

                VStack(alignment: .leading, spacing: 2) {
                    Text(system.name)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Theme.textHeading)
                    if let description = system.description, !description.isEmpty {
                        Text(description).font(.subheadline).foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            Spacer()
            Button("Edit") { isEditing = true }
                .buttonStyle(.oldAppSecondary)
            Button("Delete") {
                deletionImpact = appModel.systemDeletionImpact(id: system.id)
                isShowingDeleteConfirmation = true
            }
            .buttonStyle(.oldAppGhostDanger)
        }
        .padding(.top, 10)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $isEditing, onDismiss: { appModel.loadDashboard() }) {
            SystemFormSheet(existing: system)
        }
        // Reference: "Delete <name> and all its items and services?" — this
        // spells out the counts instead, since the delete also takes tasks,
        // records and attachments (deviation #12).
        .confirmationDialog(
            "Delete \(system.name) and everything in it?",
            isPresented: $isShowingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive, action: onDelete)
        } message: {
            Text(deletionImpact?.message ?? "This can't be undone.")
        }
    }
}
