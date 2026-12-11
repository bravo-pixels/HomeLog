import AppKit
import SwiftUI
import HomeLogCore

/// Settings' Apple Reminders section — HomeLog's replacement for the
/// reference's CalDAV and email settings (docs/plans/reminders-sync.md).
/// On/off and the account are per Mac; the lead time is stored with the data.
struct RemindersSection: View {
    @Environment(AppModel.self) private var appModel
    @AppStorage(AppModel.remindersEnabledKey) private var isEnabled = false
    @AppStorage(AppModel.remindersAccountKey) private var accountID = ""
    @State private var accounts: [RemindersStore.Account] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Apple Reminders")
                .font(.headline)
            Text("Adds upcoming tasks and due services to a “\(RemindersStore.listName)” list in Reminders, with an alert before each is due. Checking off a task there marks it done here.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Toggle("Sync with Reminders", isOn: $isEnabled)
                .onChange(of: isEnabled) {
                    appModel.remindersSettingsChanged()
                    loadAccounts()
                }

            if isEnabled {
                RemindersOptions(accountID: $accountID, accounts: accounts)
                RemindersStatusRow()
            }
        }
        .onAppear(perform: loadAccounts)
        .onChange(of: appModel.remindersStatus) { loadAccounts() }
    }

    /// Account names are only readable once access is granted.
    private func loadAccounts() {
        accounts = RemindersStore.access() == .granted ? RemindersStore.accounts() : []
    }
}

/// Account and lead time.
private struct RemindersOptions: View {
    @Environment(AppModel.self) private var appModel
    @Binding var accountID: String
    let accounts: [RemindersStore.Account]

    var body: some View {
        if !accounts.isEmpty {
            Picker("Account", selection: $accountID) {
                Text("Default (\(accounts.first?.title ?? ""))").tag("")
                ForEach(accounts) { account in
                    Text(account.title).tag(account.id)
                }
            }
            .onChange(of: accountID) { appModel.remindersSettingsChanged() }
            Text("Switching accounts leaves the list in the old account as it is.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        Stepper(value: Binding(
            get: { appModel.reminderLeadDays },
            set: { appModel.setReminderLeadDays($0) }
        ), in: 0...30) {
            Text(leadDaysLabel)
        }
    }

    private var leadDaysLabel: String {
        switch appModel.reminderLeadDays {
        case 0: "Alert on the due date"
        case 1: "Alert 1 day before"
        case let days: "Alert \(days) days before"
        }
    }
}

/// Last result, plus Sync Now — or a way to grant access.
private struct RemindersStatusRow: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        HStack {
            Text(statusText)
                .font(.callout)
                .foregroundStyle(isProblem ? Color.red : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            if appModel.remindersStatus == .denied {
                Button("Open Privacy Settings…") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .pointerCursor()
            } else {
                Button("Sync Now") {
                    appModel.refreshRemindersAndSync()
                }
                .disabled(appModel.remindersStatus == .syncing)
                .pointerCursor()
            }
        }
    }

    private var isProblem: Bool {
        switch appModel.remindersStatus {
        case .denied, .failed: true
        default: false
        }
    }

    private var statusText: String {
        switch appModel.remindersStatus {
        case .off: "Not synced yet."
        case .denied: "HomeLog doesn't have access to Reminders."
        case .syncing: "Syncing…"
        case .synced(let date, let summary):
            "Last synced \(date.formatted(date: .omitted, time: .shortened))"
                + (summary.isEmpty ? " — no changes." : ": \(summary).")
        case .failed(let message): "Couldn't sync: \(message)"
        }
    }
}
