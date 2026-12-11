import SwiftUI
import HomeLogCore

/// Global, cross-system Services destination — ported from the old app's
/// `/services` page: every service across every system, grouped by system,
/// each row navigating to `ServiceDetailPageView` on the shared Systems
/// stack (see `AppModel.navigateToService`). Mirrors `ItemsView` exactly —
/// same grouping/search/empty-state structure, reference has no per-row
/// delete here either (only from the detail page).
struct ServicesView: View {
    @Environment(AppModel.self) private var appModel
    @State private var isAddingService = false
    @State private var search = ""

    private struct Group: Identifiable {
        let systemID: String
        let systemName: String
        let services: [Service]
        var id: String { systemID }
    }

    private var filteredGroups: [Group] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = appModel.allServicesWithContext.filter { entry in
            guard !query.isEmpty else { return true }
            return entry.service.name.lowercased().contains(query)
                || (entry.service.description ?? "").lowercased().contains(query)
                || entry.systemName.lowercased().contains(query)
        }
        var servicesBySystem: [String: (systemName: String, services: [Service])] = [:]
        for entry in filtered {
            servicesBySystem[entry.service.systemId, default: (entry.systemName, [])].services.append(entry.service)
        }
        return servicesBySystem
            .map { Group(systemID: $0.key, systemName: $0.value.systemName, services: $0.value.services) }
            .sorted { $0.systemName.localizedCaseInsensitiveCompare($1.systemName) == .orderedAscending }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacingSection) {
                HStack {
                    Text("Services")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Theme.textHeading)
                    Spacer()
                    Button {
                        isAddingService = true
                    } label: {
                        Label("Add Service", systemImage: "plus")
                    }
                    .buttonStyle(.oldAppPrimary)
                }

                if appModel.allServicesWithContext.count > 4 {
                    TextField("Filter services…", text: $search)
                        .textFieldStyle(.roundedBorder)
                }

                if filteredGroups.isEmpty {
                    CompactEmptyState(
                        appModel.allServicesWithContext.isEmpty
                            ? "No services yet. Add services through a system."
                            : "No services match \"\(search)\"."
                    )
                } else {
                    VStack(alignment: .leading, spacing: 24) {
                        ForEach(filteredGroups) { group in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 8) {
                                    Button(group.systemName) {
                                        appModel.navigateToSystem(group.systemID)
                                    }
                                    .buttonStyle(.plain)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textMuted)
                                    .pointerCursor()

                                    Text("\(group.services.count) service\(group.services.count == 1 ? "" : "s")")
                                        .font(.caption)
                                        .foregroundStyle(Theme.textMuted)
                                }
                                VStack(spacing: 8) {
                                    ForEach(group.services) { service in
                                        GlobalServiceRow(service: service)
                                            .contentShape(Rectangle())
                                            .onTapGesture { appModel.navigateToService(service.id) }
                                    }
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
        .onAppear { appModel.loadAllServices() }
        .sheet(isPresented: $isAddingService) {
            ServiceFormSheet(existing: nil, requiresSystemPicker: true)
        }
    }
}

private struct GlobalServiceRow: View {
    @Environment(AppModel.self) private var appModel
    let service: Service

    private var contractorName: String? {
        guard let id = service.contractorId else { return nil }
        return appModel.contractors.first { $0.id == id }?.displayName
    }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(service.name).font(.headline).foregroundStyle(Theme.textHeading)
                if let description = service.description, !description.isEmpty {
                    Text(description).font(.caption).foregroundStyle(Theme.textMuted)
                }
                // Deliberate deviation from the reference (which never shows
                // the longer-form `notes` field in a Services row, only the
                // short `description`), requested directly: notes should be
                // glanceable from the tile, not just the edit form.
                if let notes = service.notes?.strippingHTMLForPreview() {
                    Text(notes)
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(2)
                }
                if let contractorName {
                    Label(contractorName, systemImage: "person.crop.circle")
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(Theme.textMuted)
        }
        .hoverableCardStyle()
    }
}
