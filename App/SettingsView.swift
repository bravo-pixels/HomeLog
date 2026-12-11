import SwiftUI
import HomeLogCore

/// Backs the standard macOS Settings window (⌘, / app menu > Settings…),
/// wired up via the `Settings { }` scene in HomeLogApp.
struct SettingsView: View {
    @AppStorage(AppearancePreference.storageKey) private var appearanceRawValue = AppearancePreference.system.rawValue

    var body: some View {
        Form {
            Picker("Appearance", selection: $appearanceRawValue) {
                ForEach(AppearancePreference.allCases) { preference in
                    Text(preference.label).tag(preference.rawValue)
                }
            }
            .pickerStyle(.radioGroup)

            Divider()
                .padding(.vertical, 8)

            ExportDataSection()

            Divider()
                .padding(.vertical, 8)

            RemindersSection()
        }
        .padding(20)
        .frame(width: 420)
    }
}

/// The reference's "Export data" Settings card: same title and copy, one
/// button that saves the CSV. Errors show here rather than in the main
/// window's alert, matching the reference's card-scoped error text.
private struct ExportDataSection: View {
    @Environment(AppModel.self) private var appModel
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Export data")
                .font(.headline)
            Text("Download everything — service records, tasks, and contractor info — as a single CSV file. Useful for sharing with a partner, contractor, or backing up outside the app.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Download CSV…") {
                errorMessage = nil
                do {
                    try appModel.exportData()
                } catch {
                    errorMessage = "Couldn't export: \(userFacingDescription(of: error))"
                }
            }
            .disabled(!appModel.canExportData)
            .pointerCursor()
            if let errorMessage {
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
    }
}
