import SwiftUI
import HomeLogCore

/// Outer navigation shell: a sidebar of top-level destinations matching the
/// old Next.js app's left nav rail (Dashboard/Systems/Tasks/Items/Services/
/// Spending/Records/Contractors).
struct MainShellView: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        @Bindable var appModel = appModel
        NavigationSplitView {
            List(AppDestination.allCases, selection: $appModel.selectedDestination) { destination in
                Label(destination.label, systemImage: destination.icon)
                    .pointerCursor()
                    .tag(destination)
            }
            #if DEBUG
            // Debug builds run as a separate app (com.bravopixels.homelog.debug,
            // own container and database) — make that impossible to miss.
            .navigationTitle("HomeLog Dev")
            .safeAreaInset(edge: .bottom) {
                Text("DEV")
                    .badgeStyle(Theme.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            #else
            .navigationTitle("HomeLog")
            #endif
        } detail: {
            VStack(spacing: 0) {
                if let warnings = appModel.warnings, hasVisibleWarnings(warnings) {
                    WarningsBanner(warnings: warnings)
                        .padding(8)
                }

                GlobalSearchBar()
                    .pageContentWidth()
                    .padding(.horizontal, Theme.spacingModal)
                    .padding(.top, Theme.spacingModal)
                    .padding(.bottom, Theme.spacingSection)

                Group {
                    switch appModel.selectedDestination {
                    case .dashboard:
                        DashboardView()
                    case .systems:
                        SystemsPageView()
                    case .contractors:
                        ContractorsView()
                    case .tasks:
                        TasksView()
                    case .items:
                        ItemsView()
                    case .services:
                        ServicesView()
                    case .records:
                        RecordsView()
                    case .spending:
                        SpendingView()
                    case .none:
                        Text("Select a destination")
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Theme.background)
        }
        .frame(minWidth: 900, minHeight: 480)
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { appModel.writeError != nil },
                set: { if !$0 { appModel.writeError = nil } }
            )
        ) {
            Button("OK") {}
        } message: {
            Text(appModel.writeError ?? "")
        }
    }

    private func hasVisibleWarnings(_ warnings: DatabaseSessionWarnings) -> Bool {
        warnings.conflictingLock != nil || !warnings.conflictedCopies.isEmpty
    }
}

private struct WarningsBanner: View {
    let warnings: DatabaseSessionWarnings

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let lock = warnings.conflictingLock {
                Label("Possibly also open on \(lock.deviceName)", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            if !warnings.conflictedCopies.isEmpty {
                Label(
                    "\(warnings.conflictedCopies.count) conflicted copy file(s) found in the database folder",
                    systemImage: "doc.on.doc"
                )
                .foregroundStyle(.orange)
            }
        }
        .font(.callout)
    }
}
