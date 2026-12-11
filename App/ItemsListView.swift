import SwiftUI
import HomeLogCore

/// Shown alongside TasksListView for the selected system — Items and Tasks
/// are siblings under a System in the data model (both just require
/// system_id), not a further drill-down level, so SystemDetailView switches
/// between the two rather than nesting a fourth NavigationSplitView column.
struct ItemsListView: View {
    @Environment(AppModel.self) private var appModel
    @Binding var isAddingItem: Bool
    @State private var editingItem: Item?
    @State private var search = ""

    private var filteredItems: [Item] {
        guard !search.isEmpty else { return appModel.items }
        return appModel.items.filter { item in
            item.name.localizedCaseInsensitiveContains(search)
                || (item.make ?? "").localizedCaseInsensitiveContains(search)
                || (item.model ?? "").localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Spacer()
                Button {
                    isAddingItem = true
                } label: {
                    Label("Add Item", systemImage: "plus")
                }
                .buttonStyle(.oldAppPrimary)
            }

            if appModel.items.count > 1 {
                TextField("Filter items…", text: $search)
                    .textFieldStyle(.roundedBorder)
            }

            if appModel.items.isEmpty {
                CompactEmptyState(message: "No items yet. Add your first item to this system.") {
                    Button("Add Item", action: { isAddingItem = true })
                        .buttonStyle(.oldAppPrimary)
                }
            } else if filteredItems.isEmpty {
                CompactEmptyState("No items match “\(search)”")
            } else {
                VStack(spacing: 8) {
                    ForEach(filteredItems) { item in
                        ItemRow(item: item, onEdit: { editingItem = item })
                            .contentShape(Rectangle())
                            .onTapGesture { appModel.navigateToItem(item.id) }
                    }
                }
            }
        }
        .sheet(isPresented: $isAddingItem) {
            ItemFormSheet(existing: nil)
        }
        .sheet(item: $editingItem) { item in
            ItemFormSheet(existing: item)
        }
    }
}

/// Tapping the row navigates to Item detail; the inline Edit button opens
/// the edit sheet directly without navigating — matching the old app's
/// `/systems/[id]` Items tab, which has both a card-level link and its own
/// "Edit" button per row. Unlike the old app there's no delete affordance
/// here — deleting only ever happens from the Item detail page now that it
/// exists, matching the reference (this tab never had one there either).
private struct ItemRow: View {
    let item: Item
    let onEdit: () -> Void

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
                // Reference shows only make/model + install date on this row
                // — serial number and cost are deliberately left off here,
                // shown only on the Item detail page instead.
                if let installDate = item.installDate.flatMap({ Recurrence.parseDueDate($0) }) {
                    Text("Installed \(installDate, style: .date)")
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
                // Deliberate deviation from the reference (whose Items rows
                // never show `notes` — confirmed against both the global and
                // per-system Items rows in the source, only the detail page
                // does), requested directly: notes should be glanceable from
                // the tile, not just the edit form.
                if let notes = item.notes?.strippingHTMLForPreview() {
                    Text(notes)
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(2)
                }
            }
            Spacer()
            HStack(spacing: 8) {
                Button("Edit", action: onEdit)
                    .buttonStyle(.oldAppEditPill)

                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(Theme.textMuted)
            }
        }
        .hoverableCardStyle()
    }
}

struct ItemFormSheet: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    let existing: Item?
    var requiresSystemPicker = false

    @State private var pickedSystemID: String?
    @State private var name: String
    @State private var make: String
    @State private var model: String
    @State private var serialNumber: String
    @State private var hasInstallDate: Bool
    @State private var installDate: Date
    @State private var hasCost: Bool
    @State private var cost: String
    @State private var notes: String

    init(existing: Item?, requiresSystemPicker: Bool = false) {
        self.existing = existing
        self.requiresSystemPicker = requiresSystemPicker
        let existingInstallDate = existing?.installDate.flatMap { Recurrence.parseDueDate($0) }
        _name = State(initialValue: existing?.name ?? "")
        _make = State(initialValue: existing?.make ?? "")
        _model = State(initialValue: existing?.model ?? "")
        _serialNumber = State(initialValue: existing?.serialNumber ?? "")
        _hasInstallDate = State(initialValue: existingInstallDate != nil)
        _installDate = State(initialValue: existingInstallDate ?? Date())
        _hasCost = State(initialValue: existing?.cost != nil)
        _cost = State(initialValue: existing?.cost.map { String($0) } ?? "")
        _notes = State(initialValue: existing?.notes ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(existing == nil ? "New Item" : "Edit Item")
                .font(.headline)
                .foregroundStyle(Theme.textHeading)
                .padding([.horizontal, .top])
                .padding(.bottom, 4)

            Form {
                Section {
                    if requiresSystemPicker {
                        Picker("System", selection: $pickedSystemID) {
                            Text("Choose…").tag(String?.none)
                            ForEach(appModel.allSystems) { system in
                                Text(system.name).tag(Optional(system.id))
                            }
                        }
                    }
                    TextField("Name", text: $name)
                    TextField("Make", text: $make)
                    TextField("Model", text: $model)
                    TextField("Serial Number", text: $serialNumber)
                    DateToggleRow(icon: "calendar", title: "Install date", isEnabled: $hasInstallDate, date: $installDate)
                }

                Section {
                    Toggle("Cost", isOn: $hasCost.animation())
                    if hasCost {
                        TextField("Amount", text: $cost)
                    }
                }

                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 100)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border))
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(.oldAppGhost)
                Button(existing == nil ? "Add" : "Save", action: save)
                    .buttonStyle(.oldAppPrimary)
                    .disabled(
                        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || (requiresSystemPicker && pickedSystemID == nil)
                    )
            }
            .padding()
        }
        .frame(width: 460, height: 560)
    }

    private func save() {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if requiresSystemPicker {
            guard let pickedSystemID else { return }
            appModel.selectSystem(pickedSystemID)
        }
        if let existing {
            appModel.updateItem(
                id: existing.id, name: name, make: make, model: model, serialNumber: serialNumber,
                installDate: hasInstallDate ? installDate : nil,
                cost: hasCost ? Double(cost) : nil,
                notes: notes
            )
        } else {
            appModel.addItem(
                name: name, make: make, model: model, serialNumber: serialNumber,
                installDate: hasInstallDate ? installDate : nil,
                cost: hasCost ? Double(cost) : nil,
                notes: notes
            )
        }
        dismiss()
    }
}
