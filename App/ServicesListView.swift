import SwiftUI
import HomeLogCore

/// Third SystemDetailView tab. Services are system-scoped recurring
/// arrangements (e.g. "Lawn care") that tasks/records can optionally link to
/// via service_id — this view doesn't show that linkage yet, just the
/// services themselves.
struct ServicesListView: View {
    @Environment(AppModel.self) private var appModel
    @Binding var isAddingService: Bool
    @State private var editingService: Service?

    var body: some View {
        // No ScrollView here — SystemDetailPageView's outer ScrollView
        // already wraps the tab content, matching TasksListView/
        // ItemsListView; nesting a second one here was redundant.
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Spacer()
                Button {
                    isAddingService = true
                } label: {
                    Label("Add Service", systemImage: "plus")
                }
                .buttonStyle(.oldAppPrimary)
            }

            if appModel.services.isEmpty {
                CompactEmptyState(
                    message: "No services yet. Add a recurring service like lawn care or pest control."
                ) {
                    Button("Add Service", action: { isAddingService = true })
                        .buttonStyle(.oldAppPrimary)
                }
            } else {
                VStack(spacing: 8) {
                    ForEach(appModel.services) { service in
                        ServiceRow(
                            service: service,
                            contractorName: contractorName(for: service.contractorId),
                            onEdit: { editingService = service }
                        )
                        .contentShape(Rectangle())
                        .onTapGesture { appModel.navigateToService(service.id) }
                    }
                }
            }
        }
        .sheet(isPresented: $isAddingService) {
            ServiceFormSheet(existing: nil)
        }
        .sheet(item: $editingService) { service in
            ServiceFormSheet(existing: service)
        }
    }

    private func contractorName(for id: String?) -> String? {
        guard let id else { return nil }
        return appModel.contractors.first(where: { $0.id == id })?.displayName
    }
}

/// Tapping the row navigates to Service detail (now that it exists); the
/// inline Edit button opens the edit sheet directly without navigating —
/// matching the old app's `/systems/[id]` Services tab exactly (confirmed
/// from source: a card-level `<Link>` plus its own "Edit" button per row,
/// same pattern already used by `ItemsListView.ItemRow`).
private struct ServiceRow: View {
    let service: Service
    let contractorName: String?
    let onEdit: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(service.name).font(.headline).foregroundStyle(Theme.textHeading)
                if let description = service.description, !description.isEmpty {
                    Text(description).font(.caption).foregroundStyle(Theme.textMuted)
                }
                // See ServicesView.GlobalServiceRow — same deliberate
                // deviation from the reference, requested directly.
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

struct ServiceFormSheet: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    let existing: Service?
    var requiresSystemPicker = false

    @State private var pickedSystemID: String?
    @State private var name: String
    @State private var description: String
    @State private var contractorId: String?
    @State private var notes: String

    init(existing: Service?, requiresSystemPicker: Bool = false) {
        self.existing = existing
        self.requiresSystemPicker = requiresSystemPicker
        _name = State(initialValue: existing?.name ?? "")
        _description = State(initialValue: existing?.description ?? "")
        _contractorId = State(initialValue: existing?.contractorId)
        _notes = State(initialValue: existing?.notes ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(existing == nil ? "New Service" : "Edit Service")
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
                    TextField("Description", text: $description)
                    Picker("Contractor", selection: $contractorId) {
                        Text("None").tag(String?.none)
                        ForEach(appModel.contractors) { contractor in
                            Text(contractor.displayName).tag(Optional(contractor.id))
                        }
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
        .frame(width: 420, height: 480)
    }

    private func save() {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if requiresSystemPicker {
            guard let pickedSystemID else { return }
            appModel.selectSystem(pickedSystemID)
        }
        if let existing {
            appModel.updateService(id: existing.id, name: name, description: description, contractorId: contractorId, notes: notes)
        } else {
            appModel.addService(name: name, description: description, contractorId: contractorId, notes: notes)
        }
        dismiss()
    }
}
