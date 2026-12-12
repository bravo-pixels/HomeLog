import SwiftUI
import HomeLogCore

/// Global list of every system — ported from the old Next.js app's
/// `/systems` page. No Home-selection step: the old app has no such concept
/// (single implicit home), so neither does this. Selecting a card pushes to
/// `SystemDetailPageView`; delete lives on that detail page, matching the
/// old app, but Edit is available inline per card here too (the old app has
/// it on this page specifically — Dashboard's card doesn't).
struct SystemsPageView: View {
    @Environment(AppModel.self) private var appModel
    @State private var isAddingSystem = false
    @State private var editingSystem: System?
    @State private var filterText = ""

    private var filteredSummaries: [DashboardData.SystemSummary] {
        guard !filterText.isEmpty else { return appModel.dashboardData.systemSummaries }
        return appModel.dashboardData.systemSummaries.filter { summary in
            summary.system.name.localizedCaseInsensitiveContains(filterText)
                || (summary.system.description ?? "").localizedCaseInsensitiveContains(filterText)
        }
    }

    var body: some View {
        @Bindable var appModel = appModel
        NavigationStack(path: $appModel.systemsNavigationPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.spacingSection) {
                    HStack {
                        Text("Systems")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(Theme.textHeading)
                        Spacer()
                        Button {
                            isAddingSystem = true
                        } label: {
                            Label("Add System", systemImage: "plus")
                        }
                        .buttonStyle(.oldAppPrimary)
                    }

                    if appModel.allSystems.isEmpty {
                        ContentUnavailableView {
                            Label("No Systems Yet", systemImage: "gearshape")
                        } description: {
                            Text("Add your first system — HVAC, Plumbing, Roof, etc.")
                        } actions: {
                            Button("Add System", action: { isAddingSystem = true })
                                .buttonStyle(.oldAppPrimary)
                        }
                        .padding(.top, 40)
                    } else {
                        // Reference shows the filter as soon as there's at
                        // least one system (`systems.length > 0`), not once
                        // there are "enough" to need filtering.
                        TextField("Filter systems…", text: $filterText)
                            .textFieldStyle(.roundedBorder)

                        if filteredSummaries.isEmpty {
                            Text("No systems match “\(filterText)”")
                                .font(.callout)
                                .foregroundStyle(Theme.textMuted)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 20)
                                .cardStyle()
                        } else {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                                ForEach(filteredSummaries) { summary in
                                    SystemSummaryCard(
                                        summary: summary,
                                        showsOverdueBadge: false,
                                        onEdit: { editingSystem = summary.system },
                                        onSelectCount: { tab in
                                            appModel.systemsNavigationPath.append(.system(id: summary.system.id, tab: tab))
                                        }
                                    )
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        appModel.systemsNavigationPath.append(.system(id: summary.system.id))
                                    }
                                }
                            }
                        }
                    }
                }
                .pageContentWidth()
                .padding(Theme.spacingModal)
            }
            .background(Theme.background)
            .navigationDestination(for: SystemsRoute.self) { route in
                Group {
                    switch route {
                    case .system(let id, let tab): SystemDetailPageView(systemID: id, initialTab: tab)
                    case .item(let id): ItemDetailPageView(itemID: id)
                    case .task(let id): TaskDetailPageView(taskID: id)
                    case .service(let id): ServiceDetailPageView(serviceID: id)
                    case .record(let id): RecordDetailPageView(recordID: id)
                    }
                }
                // `pushOntoSystemsStack` replaces the path, so jumping from one
                // detail page to another of the same kind (item → item from
                // global search, say) keeps the view in place with a new ID.
                // Detail pages load their `@State` snapshot in `onAppear`,
                // which wouldn't run again, leaving the old page on screen.
                // A distinct identity per route makes it a fresh page.
                .id(route)
            }
            .sheet(isPresented: $isAddingSystem, onDismiss: { appModel.loadDashboard() }) {
                SystemFormSheet(existing: nil)
            }
            .sheet(item: $editingSystem, onDismiss: { appModel.loadDashboard() }) { system in
                SystemFormSheet(existing: system)
            }
        }
        .onAppear { appModel.loadDashboard() }
    }
}

/// Single shared route type for the Systems NavigationStack — deliberately
/// one stack for both System and Item detail (rather than Items owning a
/// second, parallel stack) so there's one consistent place drill-down
/// navigation lives, reachable via `AppModel.navigateToSystem`/`navigateToItem`
/// from anywhere (Dashboard, global search, the Items list, ...).
enum SystemsRoute: Hashable, Sendable {
    case system(id: String, tab: SystemDetailTab? = nil)
    case item(id: String)
    case service(id: String)
    case record(id: String)
    case task(id: String)
}
