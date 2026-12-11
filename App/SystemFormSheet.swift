import SwiftUI
import HomeLogCore

/// Shared by SystemsListView (Add) and SystemDetailView (Edit, via its
/// header's Edit button — there's no per-row edit affordance anymore).
struct SystemFormSheet: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    let existing: System?

    @State private var name: String
    @State private var description: String
    @State private var notes: String
    @State private var icon: String?

    init(existing: System?) {
        self.existing = existing
        _name = State(initialValue: existing?.name ?? "")
        _description = State(initialValue: existing?.description ?? "")
        _notes = State(initialValue: existing?.notes ?? "")
        _icon = State(initialValue: existing?.icon)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(existing == nil ? "New System" : "Edit System")
                .font(.headline)
                .foregroundStyle(Theme.textHeading)
                .padding([.horizontal, .top])
                .padding(.bottom, 4)

            Form {
                Section {
                    HStack {
                        IconPicker(icon: $icon)
                        TextField("Name", text: $name)
                    }
                    TextField("Description", text: $description)
                }

                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 100)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Theme.border)
                        )
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(.oldAppGhost)
                Button(existing == nil ? "Add" : "Save", action: save)
                    .buttonStyle(.oldAppPrimary)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding()
        }
        .frame(width: 440, height: 460)
    }

    private func save() {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if let existing {
            appModel.updateSystem(id: existing.id, name: name, description: description, notes: notes, icon: icon)
        } else {
            appModel.addSystem(name: name, description: description, notes: notes, icon: icon)
        }
        dismiss()
    }
}
