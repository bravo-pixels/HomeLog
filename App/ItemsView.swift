import SwiftUI
import HomeLogCore

/// Global, cross-system Items destination — ported from the old app's
/// `/items` page: every item across every system, grouped by system,
/// each row navigating to `ItemDetailPageView` on the shared Systems stack
/// (see `AppModel.navigateToItem`). Unlike Tasks/Contractors, the old app's
/// Items list has no per-row delete — deleting only ever happens from the
/// Item detail page, matching that here too.
struct ItemsView: View {
    @Environment(AppModel.self) private var appModel
    @State private var isAddingItem = false
    @State private var search = ""

    private struct Group: Identifiable {
        let systemID: String
        let systemName: String
        let items: [Item]
        var id: String { systemID }
    }

    private var filteredGroups: [Group] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = appModel.allItemsWithContext.filter { entry in
            guard !query.isEmpty else { return true }
            return entry.item.name.lowercased().contains(query)
                || (entry.item.make ?? "").lowercased().contains(query)
                || (entry.item.model ?? "").lowercased().contains(query)
                || entry.systemName.lowercased().contains(query)
        }
        var itemsBySystem: [String: (systemName: String, items: [Item])] = [:]
        for entry in filtered {
            itemsBySystem[entry.item.systemId, default: (entry.systemName, [])].items.append(entry.item)
        }
        return itemsBySystem
            .map { Group(systemID: $0.key, systemName: $0.value.systemName, items: $0.value.items) }
            .sorted { $0.systemName.localizedCaseInsensitiveCompare($1.systemName) == .orderedAscending }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacingSection) {
                HStack {
                    Text("Items")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Theme.textHeading)
                    Spacer()
                    Button {
                        isAddingItem = true
                    } label: {
                        Label("Add Item", systemImage: "plus")
                    }
                    .buttonStyle(.oldAppPrimary)
                }

                if appModel.allItemsWithContext.count > 4 {
                    TextField("Filter items…", text: $search)
                        .textFieldStyle(.roundedBorder)
                }

                if filteredGroups.isEmpty {
                    if appModel.allItemsWithContext.isEmpty {
                        CompactEmptyState(message: "No items yet.") {
                            InlineTextLink("Add items through a system →") {
                                appModel.selectedDestination = .systems
                            }
                        }
                    } else {
                        CompactEmptyState("No items match \"\(search)\".")
                    }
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

                                    Text("\(group.items.count) item\(group.items.count == 1 ? "" : "s")")
                                        .font(.caption)
                                        .foregroundStyle(Theme.textMuted)
                                }
                                VStack(spacing: 8) {
                                    ForEach(group.items) { item in
                                        GlobalItemRow(item: item)
                                            .contentShape(Rectangle())
                                            .onTapGesture { appModel.navigateToItem(item.id) }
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
        .onAppear { appModel.loadAllItems() }
        .sheet(isPresented: $isAddingItem) {
            ItemFormSheet(existing: nil, requiresSystemPicker: true)
        }
    }
}

private struct GlobalItemRow: View {
    let item: Item

    private var subtitle: String {
        [item.make, item.model].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name).font(.headline).foregroundStyle(Theme.textHeading)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.caption).foregroundStyle(Theme.textSecondary)
                }
                if let installDate = item.installDate.flatMap({ Recurrence.parseDueDate($0) }) {
                    Text("Installed \(installDate.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                }
                // See ItemsListView.ItemRow — same deliberate deviation from
                // the reference, requested directly.
                if let notes = item.notes?.strippingHTMLForPreview() {
                    Text(notes)
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(2)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                if let cost = item.cost {
                    Text(cost, format: .currency(code: "USD"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.success)
                }
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(Theme.textMuted)
            }
        }
        .hoverableCardStyle()
    }
}
