import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers
import HomeLogCore

/// A task plus the cross-system names needed to render it outside its own
/// system's context — used by the global Tasks page, which (unlike the
/// per-system Tasks tab) has no implicit system to resolve these from.
struct TaskWithContext: Identifiable, Sendable {
    let task: MaintenanceTask
    let systemName: String
    let itemName: String?
    let serviceName: String?
    let contractorName: String?
    var id: String { task.id }
}

/// A due service record (see `AppModel.latestDueServiceRecords(from:)`) plus
/// the cross-system names needed to render it outside its own system's
/// context — used by the global Tasks page, which merges these in alongside
/// tasks so "what's due" isn't task-only. Mirrors `TaskWithContext`.
struct DueServiceRecordEntry: Identifiable, Sendable {
    let record: ServiceRecord
    let systemName: String
    let itemName: String?
    let serviceName: String?
    let contractorName: String?
    var id: String { record.id }
}

/// An item plus its system's name — used by the global Items page, which
/// (unlike a System's Items tab) has no implicit system to resolve this from.
struct ItemWithContext: Identifiable, Sendable {
    let item: Item
    let systemName: String
    var id: String { item.id }
}

/// A service plus its system's name — used by the global Services page,
/// same reasoning as `ItemWithContext`.
struct ServiceWithContext: Identifiable, Sendable {
    let service: Service
    let systemName: String
    var id: String { service.id }
}

/// A service record plus resolved system/item-or-service names — backs the
/// Contractor detail panel's "Service History" section, which (like the
/// global Tasks/Items pages) has no implicit system to resolve these from.
struct ContractorServiceRecordEntry: Identifiable, Sendable {
    let record: ServiceRecord
    let systemName: String
    let contextName: String?
    var id: String { record.id }
}

/// A service record plus resolved system/item/service/contractor names —
/// backs the global Records page, which (unlike `ContractorServiceRecordEntry`)
/// needs item and service kept separate (for the "System › Item" vs
/// "System › Service" breadcrumb) rather than collapsed into one context
/// string.
struct RecordWithContext: Identifiable, Sendable {
    let record: ServiceRecord
    let systemName: String
    let itemName: String?
    let serviceName: String?
    let contractorName: String?
    var id: String { record.id }
}

/// One row in the Attachments card on Item/Service/Task/Record detail —
/// mirrors the reference's joined `/api/attachments` response shape
/// (`attachment_id`/`receipt_id`/`original_name`/`mime_type`/`size`/
/// `created_at`) exactly, since `AttachmentList.tsx` reads all six fields.
struct AttachmentEntry: Identifiable, Sendable {
    let attachmentId: String
    let receiptId: String
    let originalName: String
    let mimeType: String
    let size: Int
    let createdAt: String
    var id: String { attachmentId }
}

/// Matches the reference's own four spending-entry kinds (`record`/`task`/
/// `item`/`purchase` in `app/api/spending/route.ts`) — `record` and
/// `purchase` are both backed by a `ServiceRecord` (distinguished by
/// `record_type`), `item` by an `Item`'s own purchase cost, `task` by a
/// completed `MaintenanceTask`'s cost.
enum SpendingEntryType: String, Sendable {
    case record, task, item, purchase
}

/// One row in the merged Spending feed / Dashboard's "Spent this year" —
/// backs both, since the reference computes them with the identical
/// three-way aggregation (service_records + completed tasks + item
/// purchase costs).
struct SpendingEntry: Identifiable, Sendable {
    let type: SpendingEntryType
    let rawID: String
    let title: String
    let cost: Double
    let date: Date
    let systemID: String
    let systemName: String
    let itemID: String?
    let itemName: String?
    let contractorName: String?
    var id: String { "\(type.rawValue)-\(rawID)" }
}

struct SpendingSummary: Sendable {
    var entries: [SpendingEntry] = []
    var totalYear: Double = 0
    var totalAll: Double = 0
}

/// Owns the folder picker / security-scoped bookmark (macOS-specific, hence
/// living in the app target rather than HomeLogCore) and the resulting
/// `DatabaseSession`. Exposes just enough state and mutations for the
/// current scaffold screen (a Homes list) — this grows as more of the UI
/// gets built out.
@Observable
@MainActor
final class AppModel {
    enum State {
        case needsFolder
        case opening
        case ready
        case failed(String)
    }

    /// Sidebar destination — plain UI navigation state (not persisted), so
    /// unlike everything else here it's freely settable rather than
    /// private(set); views like DashboardView change it directly to
    /// navigate (e.g. tapping a system card jumps to .systems).
    var selectedDestination: AppDestination? = .dashboard

    /// Set alongside `selectedDestination = .tasks` to deep-link into a
    /// specific filter tab (e.g. Dashboard's Overdue/Due-in-30-days tiles) —
    /// `TasksView` consumes and clears this on appear, mirroring how
    /// `SystemDetailTab` deep-links System-card taps to a specific tab.
    var pendingTasksFilter: TasksView.TaskFilter?

    /// SystemsPageView's NavigationStack path, hoisted up here (rather than
    /// local @State on that view) so global search results can deep-link
    /// straight into a system's detail page from anywhere in the app.
    var systemsNavigationPath: [SystemsRoute] = []

    /// Global search — plain UI state bound directly to the search field;
    /// `performSearch()` is called on change rather than kept continuously
    /// live.
    var searchQuery: String = ""
    private(set) var searchResults = SearchResults()

    private(set) var state: State = .needsFolder
    /// A failed save, delete or load once the database is open. Shown by
    /// `MainShellView` as a dismissible alert (which clears it); the session
    /// stays open. Only failures to open the database use `.failed`.
    var writeError: String?
    private(set) var homes: [Home] = []
    private(set) var warnings: DatabaseSessionWarnings?

    /// Global, not home-scoped — the old app has no home-selection step at
    /// all (single implicit home), and the new app's Systems page matches
    /// that: every system shows up here regardless of which Home record it
    /// belongs to under the hood.
    private(set) var allSystems: [System] = []

    private(set) var selectedSystemID: System.ID?
    private(set) var tasks: [MaintenanceTask] = []
    /// All tasks across every system, with resolved display names — backs
    /// the global Tasks destination. Unlike `tasks` (scoped to
    /// `selectedSystemID`), this is populated by `loadAllTasks()` and kept
    /// in sync by every task mutation below.
    private(set) var allTasksWithContext: [TaskWithContext] = []
    /// Due service records (see `latestDueServiceRecords(from:)`), with
    /// resolved display names — merged into the global Tasks page's
    /// Overdue/Upcoming/All tabs alongside `allTasksWithContext`. Populated
    /// by `loadDueServiceRecords()`.
    private(set) var allDueServiceRecordsWithContext: [DueServiceRecordEntry] = []
    private(set) var items: [Item] = []
    /// All items across every system, with resolved system names — backs
    /// the global Items destination. Kept in sync by every item mutation.
    private(set) var allItemsWithContext: [ItemWithContext] = []
    private(set) var services: [Service] = []
    /// All services across every system, with resolved system names — backs
    /// the global Services destination. Kept in sync by every service mutation.
    private(set) var allServicesWithContext: [ServiceWithContext] = []
    private(set) var serviceRecords: [ServiceRecord] = []
    /// All service records across every system, with resolved names — backs
    /// the global Records destination. Kept in sync by every record mutation.
    private(set) var allRecordsWithContext: [RecordWithContext] = []

    /// Contractors are shared reference data, not scoped to a home/system —
    /// loaded once per session alongside homes.
    private(set) var contractors: [Contractor] = []

    private(set) var dashboardData = DashboardData.empty
    /// Backs the global Spending destination. Kept fresh by `loadSpending()`,
    /// called on that page's `onAppear` — unlike the other `allXWithContext`
    /// caches, not kept in sync by individual mutations, since spending
    /// entries come from three different tables (records/tasks/items) and
    /// nothing mutates them specifically *as* spending entries.
    private(set) var spendingSummary = SpendingSummary()

    private var session: DatabaseSession?
    private var accessedFolderURL: URL?
    private let bookmarkKey = "databaseFolderBookmark"
    private let deviceName = Host.current().localizedName ?? "This Mac"

    // MARK: Reminders sync state (see the extension at the end of this file)

    /// False for the app's test run: tests must never touch EventKit.
    private let remindersSyncAvailable: Bool
    private(set) var remindersStatus: RemindersSyncStatus = .off
    /// Alert lead time, from the `reminder_lead_days` setting.
    private(set) var reminderLeadDays = ReminderSync.defaultLeadDays
    private var remindersSyncTimer: Task<Void, Never>?
    private var remindersSyncRunning = false
    private var remindersSyncPending = false
    private var syncedTablesObservation: SyncedTablesObservation?
    private var remindersChangeWatcher: RemindersStore.ChangeWatcher?

    /// `openSavedFolder: false` is for the app's test run, which launches the
    /// app as its test host and must not open the bookmarked (dev) database —
    /// and must not sync with Reminders either.
    init(openSavedFolder: Bool = true) {
        remindersSyncAvailable = openSavedFolder
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // Synchronously, on the main queue: the app may exit as soon as
            // this returns, so a Task could leave the lock unreleased.
            MainActor.assumeIsolated { self?.closeSession() }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // Picks up reminders checked off on another device meanwhile.
            MainActor.assumeIsolated { self?.refreshRemindersAndSync() }
        }

        if openSavedFolder, UserDefaults.standard.data(forKey: bookmarkKey) != nil {
            resolveAndOpen()
        }
    }

    /// Settings' Download CSV button needs an open database.
    var canExportData: Bool { session != nil }

    /// Settings "Export data": the reference's CSV (`/api/export`), saved
    /// wherever the user picks. Does nothing if they cancel. Throws so the
    /// Settings window can show the error itself — the `writeError` alert
    /// belongs to the main window.
    func exportData() throws {
        guard let session else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = DataExport.filename(for: Date())
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let csv = try session.database.dbQueue.read(DataExport.csv)
        try Data(csv.utf8).write(to: url, options: .atomic)
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.message = "Choose a folder for HomeLog's database. Pick a folder inside iCloud Drive or Dropbox to use HomeLog from more than one Mac (just not at the same time)."

        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let bookmark = try url.bookmarkData(
                options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil
            )
            UserDefaults.standard.set(bookmark, forKey: bookmarkKey)
            resolveAndOpen()
        } catch {
            state = .failed("Couldn't save access to that folder: \(error.localizedDescription)")
        }
    }

    /// FailureView's Try Again: drop anything left half-open by the failed
    /// attempt, then open the saved folder again.
    func retryOpen() {
        closeSession()
        resolveAndOpen()
    }

    func chooseDifferentFolder() {
        closeSession()
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        homes = []
        allSystems = []
        contractors = []
        warnings = nil
        state = .needsFolder
    }

    func addSystem(name: String, description: String, notes: String, icon: String?) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let session, !trimmedName.isEmpty else { return }
        do {
            let homeID = try resolveDefaultHomeID(session: session)
            let system = System(
                name: trimmedName,
                description: emptyToNil(description),
                notes: emptyToNil(notes),
                icon: icon,
                homeId: homeID
            )
            try session.database.dbQueue.write { db in
                try system.insert(db)
            }
            refreshAllSystems()
        } catch {
            writeError = "Couldn't save: \(userFacingDescription(of: error))"
        }
    }

    func updateSystem(id: System.ID, name: String, description: String, notes: String, icon: String?) {
        guard let session, var system = allSystems.first(where: { $0.id == id }) else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        system.name = trimmedName
        system.description = emptyToNil(description)
        system.notes = emptyToNil(notes)
        system.icon = icon
        system.updatedAt = DatabaseDate.now
        do {
            try session.database.dbQueue.write { db in try system.update(db) }
            refreshAllSystems()
        } catch {
            writeError = "Couldn't save: \(userFacingDescription(of: error))"
        }
    }

    /// Counts for the system delete confirmation; nil if they can't be read
    /// (the dialog then falls back to a generic message).
    func systemDeletionImpact(id: System.ID) -> SystemDeletionImpact? {
        guard let session else { return nil }
        return try? session.database.dbQueue.read { db in try SystemDeletionImpact.fetch(db, systemId: id) }
    }

    func deleteSystem(id: System.ID) {
        guard let session else { return }
        do {
            let freed = try session.database.deleteCleaningUpReceipts { db in
                _ = try System.deleteOne(db, key: id)
            }
            trashAttachmentFiles(freed)
            refreshAllSystems()
        } catch {
            writeError = "Couldn't delete: \(userFacingDescription(of: error))"
        }
    }

    /// Systems always need a home_id under the hood, but the UI never asks
    /// the user to pick or create one (matching the old app's single
    /// implicit home) — so the first system ever added auto-creates one.
    private func resolveDefaultHomeID(session: DatabaseSession) throws -> String {
        if let existing = homes.first { return existing.id }
        let home = Home(name: "My Home")
        try session.database.dbQueue.write { db in try home.insert(db) }
        homes = try session.database.dbQueue.read { db in
            try Home.fetchAll(db, sql: "SELECT * FROM homes ORDER BY name")
        }
        return home.id
    }

    func selectSystem(_ id: System.ID?) {
        selectedSystemID = id
        refreshTasks()
        refreshItems()
        refreshServices()
        refreshServiceRecords()
    }

    func addTask(
        title: String, dueDate: Date?, dueHasTime: Bool, repeatInterval: String?, repeatEnd: String?, cost: Double?,
        notes: String, itemId: String? = nil, serviceId: String? = nil, contractorId: String? = nil
    ) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let session, let systemID = selectedSystemID, !trimmedTitle.isEmpty else { return }
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let task = MaintenanceTask(
                title: trimmedTitle,
                description: trimmedNotes.isEmpty ? nil : trimmedNotes,
                dueDate: storedDueDate(dueDate, hasTime: dueHasTime),
                repeatInterval: (repeatInterval?.isEmpty ?? true) ? nil : repeatInterval,
                repeatEnd: (repeatEnd?.isEmpty ?? true) ? nil : repeatEnd,
                cost: cost,
                contractorId: contractorId,
                systemId: systemID,
                itemId: itemId,
                serviceId: serviceId
            )
            try session.database.dbQueue.write { db in
                try task.insert(db)
            }
            refreshTasks()
            loadAllTasks()
        } catch {
            writeError = "Couldn't save: \(userFacingDescription(of: error))"
        }
    }

    /// Looks the task up straight from the database rather than the
    /// `tasks` cache (which is scoped to `selectedSystemID`) since this is
    /// also called from the global Tasks page, editing tasks that may
    /// belong to a system other than the one currently selected.
    func updateTask(
        id: MaintenanceTask.ID, title: String, dueDate: Date?, dueHasTime: Bool, repeatInterval: String?,
        repeatEnd: String?, cost: Double?, notes: String, itemId: String? = nil, serviceId: String? = nil,
        contractorId: String? = nil
    ) {
        guard let session else { return }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }
        do {
            try session.database.dbQueue.write { db in
                guard var task = try MaintenanceTask.fetchOne(db, key: id) else { return }
                task.title = trimmedTitle
                task.description = emptyToNil(notes)
                task.dueDate = storedDueDate(dueDate, hasTime: dueHasTime)
                task.repeatInterval = (repeatInterval?.isEmpty ?? true) ? nil : repeatInterval
                task.repeatEnd = (repeatEnd?.isEmpty ?? true) ? nil : repeatEnd
                task.cost = cost
                task.itemId = itemId
                task.serviceId = serviceId
                task.contractorId = contractorId
                task.updatedAt = DatabaseDate.now
                try task.update(db)
            }
            refreshTasks()
            loadAllTasks()
        } catch {
            writeError = "Couldn't save: \(userFacingDescription(of: error))"
        }
    }

    /// A task's `due_date` as stored: 'YYYY-MM-DDTHH:MM' when the user set
    /// a time, otherwise date-only, so an untimed task stays all-day.
    private func storedDueDate(_ date: Date?, hasTime: Bool) -> String? {
        date.map { hasTime ? Recurrence.toDateTimeString($0) : Recurrence.toDateOnlyString($0) }
    }

    func deleteTasks(at offsets: IndexSet) {
        guard let session else { return }
        let ids = offsets.map { tasks[$0].id }
        do {
            let freed = try session.database.deleteCleaningUpReceipts { db in
                _ = try MaintenanceTask.deleteAll(db, keys: ids)
            }
            trashAttachmentFiles(freed)
            refreshTasks()
            loadAllTasks()
        } catch {
            writeError = "Couldn't delete: \(userFacingDescription(of: error))"
        }
    }

    /// Single-task counterpart to `deleteTasks(at:)`, for the global Tasks
    /// page's per-row delete button (no `IndexSet` into a system-scoped
    /// list to work from there).
    func deleteTask(id: MaintenanceTask.ID) {
        guard let session else { return }
        do {
            let freed = try session.database.deleteCleaningUpReceipts { db in
                _ = try MaintenanceTask.deleteOne(db, key: id)
            }
            trashAttachmentFiles(freed)
            refreshTasks()
            loadAllTasks()
        } catch {
            writeError = "Couldn't delete: \(userFacingDescription(of: error))"
        }
    }

    /// Checking a task completes it and, if it repeats, creates its next
    /// occurrence (the reference's `PATCH /api/tasks/[id]`). Unchecking a
    /// done task undoes that completion, removing the untouched next
    /// occurrence too — see `TaskCompletion` for when it's kept instead.
    /// Branches on the database's current status, not the passed-in
    /// snapshot, since callers' rows can be stale.
    func toggleTaskStatus(_ task: MaintenanceTask) {
        guard let session else { return }
        do {
            try session.database.dbQueue.write { db in
                let current = try MaintenanceTask.fetchOne(db, key: task.id)
                if current?.status == "done" {
                    try TaskCompletion.uncomplete(taskID: task.id, in: db)
                } else {
                    try TaskCompletion.complete(taskID: task.id, in: db)
                }
            }
            refreshTasks()
            loadAllTasks()
        } catch {
            writeError = "Couldn't update: \(userFacingDescription(of: error))"
        }
    }

    /// Items for a specific system, independent of `selectedSystemID` —
    /// used by TaskFormSheet's "Attach to" picker, which needs a system's
    /// items/services even when editing a task from the global Tasks page
    /// (where the task's system may not be the one currently selected).
    func items(forSystemID systemID: System.ID) -> [Item] {
        guard let session else { return [] }
        return (try? session.database.dbQueue.read { db in
            try Item.fetchAll(db, sql: "SELECT * FROM items WHERE system_id = ? ORDER BY name", arguments: [systemID])
        }) ?? []
    }

    func services(forSystemID systemID: System.ID) -> [Service] {
        guard let session else { return [] }
        return (try? session.database.dbQueue.read { db in
            try Service.fetchAll(db, sql: "SELECT * FROM services WHERE system_id = ? ORDER BY name", arguments: [systemID])
        }) ?? []
    }

    /// A single item straight from the database, independent of
    /// `selectedSystemID` — used by the Item detail page, which can be
    /// reached (via the global Items list or search) before that item's
    /// system has ever been selected.
    func fetchItem(id: Item.ID) -> Item? {
        guard let session else { return nil }
        return try? session.database.dbQueue.read { db in
            try Item.fetchOne(db, key: id)
        }
    }

    /// Same idea as `fetchItem`, for resolving a service record's item/service
    /// context regardless of which system is currently selected.
    func fetchService(id: Service.ID) -> Service? {
        guard let session else { return nil }
        return try? session.database.dbQueue.read { db in
            try Service.fetchOne(db, key: id)
        }
    }

    /// Same idea as `fetchItem` — used by the Task detail page, which can be
    /// reached (via any Tasks list, Dashboard, or search) before that task's
    /// system has ever been selected.
    func fetchTask(id: MaintenanceTask.ID) -> MaintenanceTask? {
        guard let session else { return nil }
        return try? session.database.dbQueue.read { db in
            try MaintenanceTask.fetchOne(db, key: id)
        }
    }

    /// Every service record logged against a given contractor, across every
    /// system — backs the Contractor detail panel's "Service History"
    /// section. `allSystems` is already loaded in memory, but item/service
    /// names need on-demand lookups since a record's item/service may belong
    /// to a system other than the one currently selected.
    func serviceRecords(forContractorID contractorID: String) -> [ContractorServiceRecordEntry] {
        guard let session else { return [] }
        let records = (try? session.database.dbQueue.read { db in
            try ServiceRecord.fetchAll(
                db, sql: "SELECT * FROM service_records WHERE contractor_id = ? ORDER BY date_performed DESC",
                arguments: [contractorID]
            )
        }) ?? []
        return records.map { record in
            // Same COALESCE(item.system_id, service.system_id,
            // record.system_id) resolution as the reference and
            // `loadAllRecords()` — a record's own system_id is frequently
            // null when it's attached to an item/service.
            let attachedItem = record.itemId.flatMap { fetchItem(id: $0) }
            let attachedService = record.serviceId.flatMap { fetchService(id: $0) }
            let effectiveSystemID = attachedItem?.systemId ?? attachedService?.systemId ?? record.systemId
            let systemName = effectiveSystemID.flatMap { id in allSystems.first(where: { $0.id == id })?.name } ?? ""
            let contextName = attachedItem?.name ?? attachedService?.name
            return ContractorServiceRecordEntry(record: record, systemName: systemName, contextName: contextName)
        }
    }

    func addItem(
        name: String, make: String, model: String, serialNumber: String,
        installDate: Date?, cost: Double?, notes: String
    ) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let session, let systemID = selectedSystemID, !trimmedName.isEmpty else { return }
        do {
            let item = Item(
                name: trimmedName,
                make: emptyToNil(make),
                model: emptyToNil(model),
                serialNumber: emptyToNil(serialNumber),
                installDate: installDate.map { Recurrence.toDateOnlyString($0) },
                notes: emptyToNil(notes),
                cost: cost,
                systemId: systemID
            )
            try session.database.dbQueue.write { db in
                try item.insert(db)
            }
            refreshItems()
            loadAllItems()
        } catch {
            writeError = "Couldn't save: \(userFacingDescription(of: error))"
        }
    }

    /// Looks the item up straight from the database rather than the `items`
    /// cache (which is scoped to `selectedSystemID`) since this is also
    /// called from the Item detail page, which can be reached for an item
    /// belonging to a system other than the one currently selected.
    func updateItem(
        id: Item.ID, name: String, make: String, model: String, serialNumber: String,
        installDate: Date?, cost: Double?, notes: String
    ) {
        guard let session else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        do {
            try session.database.dbQueue.write { db in
                guard var item = try Item.fetchOne(db, key: id) else { return }
                item.name = trimmedName
                item.make = emptyToNil(make)
                item.model = emptyToNil(model)
                item.serialNumber = emptyToNil(serialNumber)
                item.installDate = installDate.map { Recurrence.toDateOnlyString($0) }
                item.notes = emptyToNil(notes)
                item.cost = cost
                item.updatedAt = DatabaseDate.now
                try item.update(db)
            }
            refreshItems()
            loadAllItems()
        } catch {
            writeError = "Couldn't save: \(userFacingDescription(of: error))"
        }
    }

    func deleteItems(at offsets: IndexSet) {
        guard let session else { return }
        let ids = offsets.map { items[$0].id }
        do {
            try session.database.dbQueue.write { db in
                _ = try Item.deleteAll(db, keys: ids)
            }
            refreshItems()
            loadAllItems()
        } catch {
            writeError = "Couldn't delete: \(userFacingDescription(of: error))"
        }
    }

    /// Single-item counterpart to `deleteItems(at:)` — used by ItemsListView
    /// (filtered `ForEach`, so `IndexSet` offsets don't line up with `items`)
    /// and by the Item detail page's Delete button.
    func deleteItem(id: Item.ID) {
        guard let session else { return }
        do {
            let freed = try session.database.deleteCleaningUpReceipts { db in
                _ = try Item.deleteOne(db, key: id)
            }
            trashAttachmentFiles(freed)
            refreshItems()
            loadAllItems()
        } catch {
            writeError = "Couldn't delete: \(userFacingDescription(of: error))"
        }
    }

    func addService(name: String, description: String, contractorId: String?, notes: String) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let session, let systemID = selectedSystemID, !trimmedName.isEmpty else { return }
        do {
            let service = Service(
                name: trimmedName,
                description: emptyToNil(description),
                contractorId: contractorId,
                notes: emptyToNil(notes),
                systemId: systemID
            )
            try session.database.dbQueue.write { db in
                try service.insert(db)
            }
            refreshServices()
            loadAllServices()
        } catch {
            writeError = "Couldn't save: \(userFacingDescription(of: error))"
        }
    }

    /// Looks the service up straight from the database rather than the
    /// `services` cache (scoped to `selectedSystemID`) — same fix already
    /// applied to `updateItem`/`updateTask`, needed here now that the global
    /// Services page can open a service belonging to a system other than the
    /// one currently selected.
    func updateService(id: Service.ID, name: String, description: String, contractorId: String?, notes: String) {
        guard let session else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        do {
            try session.database.dbQueue.write { db in
                guard var service = try Service.fetchOne(db, key: id) else { return }
                service.name = trimmedName
                service.description = emptyToNil(description)
                service.contractorId = contractorId
                service.notes = emptyToNil(notes)
                service.updatedAt = DatabaseDate.now
                try service.update(db)
            }
            refreshServices()
            loadAllServices()
        } catch {
            writeError = "Couldn't save: \(userFacingDescription(of: error))"
        }
    }

    func deleteServices(at offsets: IndexSet) {
        guard let session else { return }
        let ids = offsets.map { services[$0].id }
        do {
            try session.database.dbQueue.write { db in
                _ = try Service.deleteAll(db, keys: ids)
            }
            refreshServices()
            loadAllServices()
        } catch {
            writeError = "Couldn't delete: \(userFacingDescription(of: error))"
        }
    }

    /// Single-service counterpart to `deleteServices(at:)` — used by the
    /// global Services page and the Service detail page's Delete button,
    /// neither of which has an `IndexSet` into the system-scoped `services`
    /// array to work from.
    func deleteService(id: Service.ID) {
        guard let session else { return }
        do {
            let freed = try session.database.deleteCleaningUpReceipts { db in
                _ = try Service.deleteOne(db, key: id)
            }
            trashAttachmentFiles(freed)
            refreshServices()
            loadAllServices()
        } catch {
            writeError = "Couldn't delete: \(userFacingDescription(of: error))"
        }
    }

    func addServiceRecord(
        title: String, datePerformed: Date, cost: Double?, recordType: String, notes: String,
        contractorId: String? = nil, nextDueDate: Date? = nil, repeatInterval: String? = nil,
        itemId: String? = nil, serviceId: String? = nil
    ) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let session, let systemID = selectedSystemID, !trimmedTitle.isEmpty else { return }
        do {
            let record = ServiceRecord(
                title: trimmedTitle,
                description: emptyToNil(notes),
                datePerformed: Recurrence.toDateOnlyString(datePerformed),
                cost: cost,
                contractorId: contractorId,
                itemId: itemId,
                systemId: systemID,
                serviceId: serviceId,
                nextDueDate: nextDueDate.map { Recurrence.toDateOnlyString($0) },
                repeatInterval: (repeatInterval?.isEmpty ?? true) ? nil : repeatInterval,
                recordType: recordType
            )
            try session.database.dbQueue.write { db in
                try record.insert(db)
            }
            refreshServiceRecords()
            loadAllRecords()
            loadDueServiceRecords()
        } catch {
            writeError = "Couldn't save: \(userFacingDescription(of: error))"
        }
    }

    /// Looks the record up straight from the database rather than the
    /// `serviceRecords` cache (scoped to `selectedSystemID`) — same fix
    /// already applied to `updateItem`/`updateTask`, needed here now that
    /// the global Records/Spending pages can open a record belonging to a
    /// system other than the one currently selected.
    func updateServiceRecord(
        id: ServiceRecord.ID, title: String, datePerformed: Date, cost: Double?, recordType: String, notes: String,
        contractorId: String? = nil, nextDueDate: Date? = nil, repeatInterval: String? = nil,
        itemId: String? = nil, serviceId: String? = nil
    ) {
        guard let session else { return }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }
        do {
            try session.database.dbQueue.write { db in
                guard var record = try ServiceRecord.fetchOne(db, key: id) else { return }
                record.title = trimmedTitle
                record.description = emptyToNil(notes)
                record.datePerformed = Recurrence.toDateOnlyString(datePerformed)
                record.cost = cost
                record.contractorId = contractorId
                record.itemId = itemId
                record.serviceId = serviceId
                record.nextDueDate = nextDueDate.map { Recurrence.toDateOnlyString($0) }
                record.repeatInterval = (repeatInterval?.isEmpty ?? true) ? nil : repeatInterval
                record.recordType = recordType
                record.updatedAt = DatabaseDate.now
                try record.update(db)
            }
            refreshServiceRecords()
            loadAllRecords()
            loadDueServiceRecords()
        } catch {
            writeError = "Couldn't save: \(userFacingDescription(of: error))"
        }
    }

    func deleteServiceRecords(at offsets: IndexSet) {
        guard let session else { return }
        let ids = offsets.map { serviceRecords[$0].id }
        do {
            try session.database.dbQueue.write { db in
                _ = try ServiceRecord.deleteAll(db, keys: ids)
            }
            refreshServiceRecords()
            loadAllRecords()
            loadDueServiceRecords()
        } catch {
            writeError = "Couldn't delete: \(userFacingDescription(of: error))"
        }
    }

    /// Single-record counterpart to `deleteServiceRecords(at:)` — used by
    /// the global Records page and the Record detail page's Delete button.
    func deleteServiceRecord(id: ServiceRecord.ID) {
        guard let session else { return }
        do {
            let freed = try session.database.deleteCleaningUpReceipts { db in
                _ = try ServiceRecord.deleteOne(db, key: id)
            }
            trashAttachmentFiles(freed)
            refreshServiceRecords()
            loadAllRecords()
            loadDueServiceRecords()
        } catch {
            writeError = "Couldn't delete: \(userFacingDescription(of: error))"
        }
    }

    /// A single service record straight from the database, independent of
    /// `selectedSystemID` — used by the Record detail page, which can be
    /// reached before that record's system has ever been selected.
    func fetchServiceRecord(id: ServiceRecord.ID) -> ServiceRecord? {
        guard let session else { return nil }
        return try? session.database.dbQueue.read { db in
            try ServiceRecord.fetchOne(db, key: id)
        }
    }

    /// Backs every detail page's Attachments card — mirrors `GET
    /// /api/attachments`'s query, just expressed as a typed fetch + Swift-
    /// side join (matching this file's existing style) rather than a raw
    /// SQL join. Exactly one of the four ids should be passed.
    func loadAttachments(
        itemId: Item.ID? = nil, serviceId: Service.ID? = nil,
        serviceRecordId: ServiceRecord.ID? = nil, taskId: MaintenanceTask.ID? = nil
    ) -> [AttachmentEntry] {
        guard let session else { return [] }
        return (try? session.database.dbQueue.read { db -> [AttachmentEntry] in
            let attachments: [Attachment]
            if let itemId {
                attachments = try Attachment.fetchAll(db, sql: "SELECT * FROM attachments WHERE item_id = ?", arguments: [itemId])
            } else if let serviceId {
                attachments = try Attachment.fetchAll(db, sql: "SELECT * FROM attachments WHERE service_id = ?", arguments: [serviceId])
            } else if let serviceRecordId {
                attachments = try Attachment.fetchAll(
                    db, sql: "SELECT * FROM attachments WHERE service_record_id = ?", arguments: [serviceRecordId]
                )
            } else if let taskId {
                attachments = try Attachment.fetchAll(db, sql: "SELECT * FROM attachments WHERE task_id = ?", arguments: [taskId])
            } else {
                attachments = []
            }
            let receiptsByID = Dictionary(
                uniqueKeysWithValues: try Receipt.fetchAll(db, keys: attachments.map(\.receiptId)).map { ($0.id, $0) }
            )
            return attachments
                .compactMap { attachment -> AttachmentEntry? in
                    guard let receipt = receiptsByID[attachment.receiptId] else { return nil }
                    return AttachmentEntry(
                        attachmentId: attachment.id, receiptId: receipt.id,
                        originalName: receipt.originalName, mimeType: receipt.mimeType,
                        size: receipt.size, createdAt: receipt.createdAt
                    )
                }
                .sorted { $0.createdAt > $1.createdAt }
        }) ?? []
    }

    /// Backs every detail page's "+ Add file". Validates + copies the file
    /// via `AttachmentStorage`, inserts one `Receipt` row plus one (or, for
    /// a record with `alsoAttachToItem`, two) `Attachment` link rows.
    /// Branches exactly like the reference's `POST /api/attachments`: a
    /// record's file always links to the record itself, optionally *also*
    /// to the record's own parent item (or service, if it has no item) so
    /// the same upload shows on both pages without duplicating it; task/
    /// item/service files link directly to that one owner. Throws (rather
    /// than setting `state`, unlike most methods here) so the Attachments
    /// card can show the error inline, matching the reference's own
    /// card-scoped error text instead of a page-level failure banner.
    func addAttachment(
        fileURL: URL,
        itemId: Item.ID? = nil,
        serviceId: Service.ID? = nil,
        serviceRecordId: ServiceRecord.ID? = nil,
        taskId: MaintenanceTask.ID? = nil,
        alsoAttachToItem: Bool = false
    ) throws {
        guard let session, let accessedFolderURL else { return }
        let saved = try AttachmentStorage.saveFile(from: fileURL, into: accessedFolderURL)

        let receipt = Receipt(
            filename: saved.storedName, originalName: saved.originalName,
            mimeType: saved.mimeType, size: saved.size, serviceRecordId: serviceRecordId
        )

        try session.database.dbQueue.write { db in
            try receipt.insert(db)

            if let serviceRecordId {
                try Attachment(receiptId: receipt.id, serviceRecordId: serviceRecordId).insert(db)
                if alsoAttachToItem, let record = try ServiceRecord.fetchOne(db, key: serviceRecordId) {
                    if let recordItemId = record.itemId {
                        try Attachment(receiptId: receipt.id, itemId: recordItemId).insert(db)
                    } else if let recordServiceId = record.serviceId {
                        try Attachment(receiptId: receipt.id, serviceId: recordServiceId).insert(db)
                    }
                }
            } else if let taskId {
                try Attachment(receiptId: receipt.id, taskId: taskId).insert(db)
            } else if let itemId {
                try Attachment(receiptId: receipt.id, itemId: itemId).insert(db)
            } else if let serviceId {
                try Attachment(receiptId: receipt.id, serviceId: serviceId).insert(db)
            }
        }
    }

    /// Deletes one `Attachment` link row; if no other link row still
    /// references that receipt, deletes the `Receipt` row and the
    /// underlying file too — matches `DELETE /api/attachments/[id]` (a file
    /// linked from two places survives removal from one of them), except
    /// that the file goes to the Trash (deviation #13).
    ///
    /// Not `deleteCleaningUpReceipts`: that keeps a record's receipt, while
    /// removing a record's last attachment must delete it.
    func deleteAttachment(id: Attachment.ID) {
        guard let session else { return }
        do {
            let freedFile = try session.database.dbQueue.write { db -> ReceiptCleanup.FreedFile? in
                guard let attachment = try Attachment.fetchOne(db, key: id) else { return nil }
                _ = try Attachment.deleteOne(db, key: id)

                let remainingLinks = try Attachment.fetchAll(
                    db, sql: "SELECT * FROM attachments WHERE receipt_id = ?", arguments: [attachment.receiptId]
                )
                guard remainingLinks.isEmpty, let receipt = try Receipt.fetchOne(db, key: attachment.receiptId) else {
                    return nil
                }
                _ = try Receipt.deleteOne(db, key: attachment.receiptId)
                return ReceiptCleanup.FreedFile(storedName: receipt.filename, originalName: receipt.originalName)
            }
            // Only after the commit, so a failed delete never loses the file.
            trashAttachmentFiles(freedFile.map { [$0] } ?? [])
        } catch {
            writeError = "Couldn't delete: \(userFacingDescription(of: error))"
        }
    }

    /// Moves files freed by a committed delete to the Trash. Called only
    /// after the write returns, so a failed delete never loses a file.
    private func trashAttachmentFiles(_ files: [ReceiptCleanup.FreedFile]) {
        guard let accessedFolderURL else { return }
        for file in files {
            AttachmentStorage.trashFile(storedName: file.storedName, originalName: file.originalName, in: accessedFolderURL)
        }
    }

    /// Opens an attachment in the user's default app for its file type —
    /// the macOS equivalent of the reference's `/api/files/[id]` download
    /// link.
    func openAttachment(_ entry: AttachmentEntry) {
        guard let session, let accessedFolderURL else { return }
        do {
            guard let receipt = try session.database.dbQueue.read({ db in try Receipt.fetchOne(db, key: entry.receiptId) }) else { return }
            guard let url = AttachmentStorage.fileURL(for: receipt.filename, in: accessedFolderURL) else {
                writeError = "Couldn't open file: its stored name isn't a valid file name."
                return
            }
            NSWorkspace.shared.open(url)
        } catch {
            writeError = "Couldn't open file: \(userFacingDescription(of: error))"
        }
    }

    func addContractor(name: String, company: String, phone: String, email: String, specialty: String, notes: String) {
        guard let session else { return }
        let contractor = Contractor(
            name: emptyToNil(name),
            company: emptyToNil(company),
            phone: emptyToNil(phone),
            email: emptyToNil(email),
            specialty: emptyToNil(specialty),
            notes: emptyToNil(notes)
        )
        guard contractor.name != nil || contractor.company != nil else { return }
        do {
            try session.database.dbQueue.write { db in
                try contractor.insert(db)
            }
            refreshContractors()
        } catch {
            writeError = "Couldn't save: \(userFacingDescription(of: error))"
        }
    }

    func updateContractor(
        id: Contractor.ID, name: String, company: String, phone: String, email: String, specialty: String, notes: String
    ) {
        guard let session, var contractor = contractors.first(where: { $0.id == id }) else { return }
        let newName = emptyToNil(name)
        let newCompany = emptyToNil(company)
        guard newName != nil || newCompany != nil else { return }
        contractor.name = newName
        contractor.company = newCompany
        contractor.phone = emptyToNil(phone)
        contractor.email = emptyToNil(email)
        contractor.specialty = emptyToNil(specialty)
        contractor.notes = emptyToNil(notes)
        contractor.updatedAt = DatabaseDate.now
        do {
            try session.database.dbQueue.write { db in try contractor.update(db) }
            refreshContractors()
        } catch {
            writeError = "Couldn't save: \(userFacingDescription(of: error))"
        }
    }

    func deleteContractors(at offsets: IndexSet) {
        guard let session else { return }
        let ids = offsets.map { contractors[$0].id }
        do {
            try session.database.dbQueue.write { db in
                _ = try Contractor.deleteAll(db, keys: ids)
            }
            refreshContractors()
        } catch {
            writeError = "Couldn't delete: \(userFacingDescription(of: error))"
        }
    }

    /// Links that keep this contractor's history, for the delete
    /// confirmation; nil if they can't be read.
    func contractorDeletionImpact(id: Contractor.ID) -> ContractorDeletionImpact? {
        guard let session else { return nil }
        return try? session.database.dbQueue.read { db in try ContractorDeletionImpact.fetch(db, contractorId: id) }
    }

    /// Single-id delete for the Contractor detail panel's Delete button —
    /// `deleteContractors(at:)` above is an offset-based leftover that isn't
    /// called anywhere; this mirrors the id-based convention every other
    /// entity's delete method already uses (deleteSystem(id:), deleteItem(id:), ...).
    func deleteContractor(id: Contractor.ID) {
        guard let session else { return }
        do {
            try session.database.dbQueue.write { db in
                _ = try Contractor.deleteOne(db, key: id)
            }
            refreshContractors()
        } catch {
            writeError = "Couldn't delete: \(userFacingDescription(of: error))"
        }
    }

    /// Recomputes the global Tasks page's cross-system list. Called when
    /// that destination is selected/appears and after every task mutation
    /// (add/update/delete/toggle) so it stays in sync no matter which
    /// screen made the change.
    func loadAllTasks() {
        guard let session else {
            allTasksWithContext = []
            return
        }
        do {
            let (allTasks, systems, items, services, contractors) = try session.database.dbQueue.read { db in
                (
                    try MaintenanceTask.fetchAll(db, sql: "SELECT * FROM tasks ORDER BY due_date IS NULL, due_date"),
                    try System.fetchAll(db, sql: "SELECT * FROM systems"),
                    try Item.fetchAll(db, sql: "SELECT * FROM items"),
                    try Service.fetchAll(db, sql: "SELECT * FROM services"),
                    try Contractor.fetchAll(db, sql: "SELECT * FROM contractors")
                )
            }
            let systemsByID = Dictionary(uniqueKeysWithValues: systems.map { ($0.id, $0) })
            let itemsByID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
            let servicesByID = Dictionary(uniqueKeysWithValues: services.map { ($0.id, $0) })
            let contractorsByID = Dictionary(uniqueKeysWithValues: contractors.map { ($0.id, $0) })

            allTasksWithContext = allTasks.map { task in
                TaskWithContext(
                    task: task,
                    systemName: systemsByID[task.systemId]?.name ?? "",
                    itemName: task.itemId.flatMap { itemsByID[$0]?.name },
                    serviceName: task.serviceId.flatMap { servicesByID[$0]?.name },
                    contractorName: task.contractorId.flatMap { contractorsByID[$0]?.displayName }
                )
            }
        } catch {
            allTasksWithContext = []
        }
    }

    /// The latest record per series that has a `next_due_date` set. A
    /// series is keyed by `itemId`, then `serviceId`, then (for records
    /// attached only at the system level, e.g. whole-house filters with no
    /// item/service entity of their own) `systemId + title`. A record must
    /// have at least one of `itemId`/`serviceId`/`systemId` to be eligible.
    /// `allRecords` must already be `ORDER BY date_performed DESC` (both
    /// call sites fetch it that way), so the first record seen per group is
    /// the most recent one. Shared by `loadDashboard()` (buckets these into
    /// a 30-day window) and `loadDueServiceRecords()` (no date filtering —
    /// backs the Tasks page's "All" tab) so the resolution rule lives in
    /// exactly one place.
    private static func latestDueServiceRecords(from allRecords: [ServiceRecord]) -> [ServiceRecord] {
        var seenGroups: Set<String> = []
        var result: [ServiceRecord] = []
        for record in allRecords {
            guard record.nextDueDate.flatMap({ Recurrence.parseDueDate($0) }) != nil else { continue }
            guard record.itemId != nil || record.serviceId != nil || record.systemId != nil else { continue }
            let groupKey: String
            if let itemId = record.itemId {
                groupKey = "item:\(itemId)"
            } else if let serviceId = record.serviceId {
                groupKey = "service:\(serviceId)"
            } else {
                // System-only records (no item/service entity to anchor a
                // series to) — group by system + title instead, since
                // distinct recurring things done directly against the same
                // system (e.g. a whole-house filter vs. a de-scaler) are
                // separate series, not one.
                groupKey = "system:\(record.systemId ?? "")|\(record.title)"
            }
            guard seenGroups.insert(groupKey).inserted else { continue }
            result.append(record)
        }
        return result
    }

    /// Recomputes the global Tasks page's due-service-record list — the
    /// records `latestDueServiceRecords(from:)` selects, merged into the
    /// Overdue/Upcoming/All tabs alongside `allTasksWithContext`. An
    /// independent fetch rather than shared state with `loadDashboard()`,
    /// matching how `loadAllItems()`/`loadAllServices()`/`loadAllRecords()`
    /// are each independent too.
    func loadDueServiceRecords() {
        guard let session else {
            allDueServiceRecordsWithContext = []
            return
        }
        do {
            let (allRecords, systems, items, services, contractors) = try session.database.dbQueue.read { db in
                (
                    try ServiceRecord.fetchAll(db, sql: "SELECT * FROM service_records ORDER BY date_performed DESC"),
                    try System.fetchAll(db, sql: "SELECT * FROM systems"),
                    try Item.fetchAll(db, sql: "SELECT * FROM items"),
                    try Service.fetchAll(db, sql: "SELECT * FROM services"),
                    try Contractor.fetchAll(db, sql: "SELECT * FROM contractors")
                )
            }
            let systemsByID = Dictionary(uniqueKeysWithValues: systems.map { ($0.id, $0) })
            let itemsByID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
            let servicesByID = Dictionary(uniqueKeysWithValues: services.map { ($0.id, $0) })
            let contractorsByID = Dictionary(uniqueKeysWithValues: contractors.map { ($0.id, $0) })

            allDueServiceRecordsWithContext = Self.latestDueServiceRecords(from: allRecords).compactMap { record in
                let effectiveSystemID = record.itemId.flatMap { itemsByID[$0]?.systemId }
                    ?? record.serviceId.flatMap { servicesByID[$0]?.systemId }
                    ?? record.systemId
                guard let systemId = effectiveSystemID, let systemName = systemsByID[systemId]?.name else { return nil }
                return DueServiceRecordEntry(
                    record: record, systemName: systemName,
                    itemName: record.itemId.flatMap { itemsByID[$0]?.name },
                    serviceName: record.serviceId.flatMap { servicesByID[$0]?.name },
                    contractorName: record.contractorId.flatMap { contractorsByID[$0]?.displayName }
                )
            }
        } catch {
            allDueServiceRecordsWithContext = []
        }
    }

    /// Recomputes the global Items page's cross-system list. Called when
    /// that destination is selected/appears and after every item mutation.
    func loadAllItems() {
        guard let session else {
            allItemsWithContext = []
            return
        }
        do {
            let (allItems, systems) = try session.database.dbQueue.read { db in
                (
                    try Item.fetchAll(db, sql: "SELECT * FROM items ORDER BY name"),
                    try System.fetchAll(db, sql: "SELECT * FROM systems")
                )
            }
            let systemsByID = Dictionary(uniqueKeysWithValues: systems.map { ($0.id, $0) })
            allItemsWithContext = allItems.map { item in
                ItemWithContext(item: item, systemName: systemsByID[item.systemId]?.name ?? "")
            }
        } catch {
            allItemsWithContext = []
        }
    }

    func loadAllServices() {
        guard let session else {
            allServicesWithContext = []
            return
        }
        do {
            let (allServices, systems) = try session.database.dbQueue.read { db in
                (
                    try Service.fetchAll(db, sql: "SELECT * FROM services ORDER BY name"),
                    try System.fetchAll(db, sql: "SELECT * FROM systems")
                )
            }
            let systemsByID = Dictionary(uniqueKeysWithValues: systems.map { ($0.id, $0) })
            allServicesWithContext = allServices.map { service in
                ServiceWithContext(service: service, systemName: systemsByID[service.systemId]?.name ?? "")
            }
        } catch {
            allServicesWithContext = []
        }
    }

    func loadAllRecords() {
        guard let session else {
            allRecordsWithContext = []
            return
        }
        do {
            let (allRecords, systems, allItems, allServices, allContractors) = try session.database.dbQueue.read { db in
                (
                    try ServiceRecord.fetchAll(db, sql: "SELECT * FROM service_records ORDER BY date_performed DESC"),
                    try System.fetchAll(db, sql: "SELECT * FROM systems"),
                    try Item.fetchAll(db, sql: "SELECT * FROM items"),
                    try Service.fetchAll(db, sql: "SELECT * FROM services"),
                    try Contractor.fetchAll(db, sql: "SELECT * FROM contractors")
                )
            }
            let systemsByID = Dictionary(uniqueKeysWithValues: systems.map { ($0.id, $0) })
            let itemsByID = Dictionary(uniqueKeysWithValues: allItems.map { ($0.id, $0) })
            let servicesByID = Dictionary(uniqueKeysWithValues: allServices.map { ($0.id, $0) })
            let contractorsByID = Dictionary(uniqueKeysWithValues: allContractors.map { ($0.id, $0) })
            allRecordsWithContext = allRecords.map { record in
                // Matches the reference's own resolution exactly (see
                // app/api/spending/route.ts: `COALESCE(i.system_id,
                // sv.system_id, sr.system_id)`) — a record's own system_id
                // can be (and often is, for imported data) null when it's
                // attached to an item/service, since the system is only
                // ever implied through that attachment, not duplicated onto
                // the record itself.
                let effectiveSystemID = record.itemId.flatMap { itemsByID[$0]?.systemId }
                    ?? record.serviceId.flatMap { servicesByID[$0]?.systemId }
                    ?? record.systemId
                return RecordWithContext(
                    record: record,
                    systemName: effectiveSystemID.flatMap { systemsByID[$0]?.name } ?? "",
                    itemName: record.itemId.flatMap { itemsByID[$0]?.name },
                    serviceName: record.serviceId.flatMap { servicesByID[$0]?.name },
                    contractorName: record.contractorId.flatMap { contractorsByID[$0]?.displayName }
                )
            }
        } catch {
            allRecordsWithContext = []
        }
    }

    /// Recomputes cross-system dashboard aggregates. Called when the
    /// Dashboard destination is selected/appears rather than kept
    /// continuously in sync with every mutation elsewhere — matches how the
    /// old app's dashboard only refreshed on page load, not live.
    func loadDashboard() {
        guard let session else {
            dashboardData = .empty
            return
        }
        do {
            let (allSystems, allItems, allServices, allTasks, allRecords, allContractors) = try session.database.dbQueue.read { db in
                (
                    try System.fetchAll(db, sql: "SELECT * FROM systems ORDER BY name"),
                    try Item.fetchAll(db, sql: "SELECT * FROM items"),
                    try Service.fetchAll(db, sql: "SELECT * FROM services"),
                    try MaintenanceTask.fetchAll(db, sql: "SELECT * FROM tasks"),
                    try ServiceRecord.fetchAll(db, sql: "SELECT * FROM service_records ORDER BY date_performed DESC"),
                    try Contractor.fetchAll(db, sql: "SELECT * FROM contractors")
                )
            }
            // Overdue/upcoming/system-summary task counts only ever consider
            // open tasks; completed ones matter only for spentThisYear below.
            let openTasks = allTasks.filter { $0.status != "done" }
            let doneTasks = allTasks.filter { $0.status == "done" }

            let systemsByID = Dictionary(uniqueKeysWithValues: allSystems.map { ($0.id, $0) })
            let itemsByID = Dictionary(uniqueKeysWithValues: allItems.map { ($0.id, $0) })
            let servicesByID = Dictionary(uniqueKeysWithValues: allServices.map { ($0.id, $0) })
            let contractorsByID = Dictionary(uniqueKeysWithValues: allContractors.map { ($0.id, $0) })

            func contextName(itemId: String?, serviceId: String?) -> String? {
                if let itemId, let item = itemsByID[itemId] { return item.name }
                if let serviceId, let service = servicesByID[serviceId] { return service.name }
                return nil
            }

            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date())
            let in30Days = calendar.date(byAdding: .day, value: 30, to: today) ?? today

            var overdue: [DashboardData.TaskEntry] = []
            var upcoming: [DashboardData.TaskEntry] = []
            for task in openTasks {
                guard let dueDateString = task.dueDate, let dueDate = Recurrence.parseDueDate(dueDateString) else { continue }
                guard let systemName = systemsByID[task.systemId]?.name else { continue }
                let entry = DashboardData.TaskEntry(
                    task: task, systemName: systemName,
                    contextName: contextName(itemId: task.itemId, serviceId: task.serviceId)
                )
                if dueDate < today {
                    overdue.append(entry)
                } else if dueDate < in30Days {
                    upcoming.append(entry)
                }
            }
            overdue.sort { ($0.task.dueDate ?? "") < ($1.task.dueDate ?? "") }
            upcoming.sort { ($0.task.dueDate ?? "") < ($1.task.dueDate ?? "") }

            // Recurring/reminder service records: the due date for a given
            // (item, service) pairing is next_due_date on the most recently
            // performed record in that group that actually has one set —
            // not simply "the latest record's next_due_date, if any", which
            // would silently drop a still-valid future due date whenever a
            // newer, unrelated record (e.g. a one-off purchase) gets logged
            // against the same item without setting a due date itself. Same
            // resolution `loadDueServiceRecords()` uses for the Tasks page,
            // via the shared `latestDueServiceRecords(from:)` helper below.
            var overdueRecords: [DashboardData.RecordEntry] = []
            var upcomingRecords: [DashboardData.RecordEntry] = []
            for record in Self.latestDueServiceRecords(from: allRecords) {
                guard let nextDueDate = record.nextDueDate.flatMap({ Recurrence.parseDueDate($0) }) else { continue }
                let effectiveSystemID = record.itemId.flatMap { itemsByID[$0]?.systemId }
                    ?? record.serviceId.flatMap { servicesByID[$0]?.systemId }
                    ?? record.systemId
                guard let systemId = effectiveSystemID, let systemName = systemsByID[systemId]?.name else { continue }
                let entry = DashboardData.RecordEntry(
                    record: record, systemName: systemName,
                    contextName: contextName(itemId: record.itemId, serviceId: record.serviceId)
                )
                if nextDueDate < today {
                    overdueRecords.append(entry)
                } else if nextDueDate < in30Days {
                    upcomingRecords.append(entry)
                }
            }
            overdueRecords.sort { ($0.record.nextDueDate ?? "") < ($1.record.nextDueDate ?? "") }
            upcomingRecords.sort { ($0.record.nextDueDate ?? "") < ($1.record.nextDueDate ?? "") }

            // Same COALESCE(item.system_id, service.system_id,
            // record.system_id) resolution as `loadAllRecords()` — a plain
            // `record.systemId` guard here silently dropped every
            // item/service-attached record (a common case, not an edge
            // case) from "Recent records" entirely.
            let recentRecords = allRecords.prefix(5).compactMap { record -> DashboardData.RecordEntry? in
                let effectiveSystemID = record.itemId.flatMap { itemsByID[$0]?.systemId }
                    ?? record.serviceId.flatMap { servicesByID[$0]?.systemId }
                    ?? record.systemId
                guard let systemId = effectiveSystemID, let systemName = systemsByID[systemId]?.name else { return nil }
                return DashboardData.RecordEntry(
                    record: record, systemName: systemName,
                    contextName: contextName(itemId: record.itemId, serviceId: record.serviceId)
                )
            }

            // Matches the reference's own /api/dashboard aggregation exactly
            // (confirmed identical to /api/spending's) — service_records +
            // completed tasks + item purchase costs, not service_records
            // alone. Previously only summed `allRecords`, silently missing
            // completed-task and item-purchase costs since Dashboard was
            // first built.
            let spendingEntries = Self.mergeSpendingEntries(
                records: allRecords, doneTasks: doneTasks, items: allItems,
                systemsByID: systemsByID, itemsByID: itemsByID, servicesByID: servicesByID,
                contractorsByID: contractorsByID
            )
            let currentYear = calendar.component(.year, from: Date())
            let spentThisYear = spendingEntries
                .filter { calendar.component(.year, from: $0.date) == currentYear }
                .reduce(0.0) { $0 + $1.cost }

            // Matches the reference's spending-trend cards exactly: monthly
            // bars cover the trailing 6 calendar months (this month back 5),
            // grouped by month with no zero-fill for empty months; the
            // system meters cover this calendar year only, sorted
            // descending, capped at 6 systems (`ORDER BY total DESC LIMIT 6`).
            let startOfThisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: today)) ?? today
            let sixMonthsAgo = calendar.date(byAdding: .month, value: -5, to: startOfThisMonth) ?? startOfThisMonth
            var monthTotals: [DateComponents: Double] = [:]
            for entry in spendingEntries where entry.date >= sixMonthsAgo {
                let comps = calendar.dateComponents([.year, .month], from: entry.date)
                monthTotals[comps, default: 0] += entry.cost
            }
            let spendByMonth = monthTotals.compactMap { comps, total -> DashboardData.MonthSpend? in
                guard let monthStart = calendar.date(from: comps) else { return nil }
                return DashboardData.MonthSpend(monthStart: monthStart, total: total)
            }.sorted { $0.monthStart < $1.monthStart }

            var systemTotals: [String: Double] = [:]
            for entry in spendingEntries where calendar.component(.year, from: entry.date) == currentYear {
                systemTotals[entry.systemID, default: 0] += entry.cost
            }
            let spendBySystem = systemTotals.compactMap { systemID, total -> DashboardData.SystemSpend? in
                guard let systemName = systemsByID[systemID]?.name else { return nil }
                return DashboardData.SystemSpend(systemID: systemID, systemName: systemName, total: total)
            }.sorted { $0.total > $1.total }.prefix(6)

            let summaries = allSystems.map { system -> DashboardData.SystemSummary in
                let systemTasks = openTasks.filter { $0.systemId == system.id }
                let overdueCount = systemTasks.filter { task in
                    guard let dueDateString = task.dueDate, let dueDate = Recurrence.parseDueDate(dueDateString) else { return false }
                    return dueDate < today
                }.count
                return DashboardData.SystemSummary(
                    system: system,
                    itemCount: allItems.count(where: { $0.systemId == system.id }),
                    taskCount: systemTasks.count,
                    overdueCount: overdueCount,
                    serviceCount: allServices.count(where: { $0.systemId == system.id })
                )
            }

            dashboardData = DashboardData(
                overdueTasks: overdue, upcomingTasks: upcoming,
                overdueRecords: overdueRecords, upcomingRecords: upcomingRecords,
                recentRecords: Array(recentRecords),
                systemSummaries: summaries, spentThisYear: spentThisYear,
                spendByMonth: spendByMonth, spendBySystem: Array(spendBySystem)
            )
        } catch {
            writeError = "Couldn't load dashboard: \(userFacingDescription(of: error))"
        }
    }

    /// Backs the global Spending page. Independent fetch from
    /// `loadDashboard()` (which needs the same merge for `spentThisYear`)
    /// rather than sharing one in-memory result, matching how
    /// `loadAllItems()`/`loadAllServices()`/`loadAllRecords()` are each
    /// independent too — this page can be opened without ever visiting
    /// Dashboard first.
    func loadSpending() {
        guard let session else {
            spendingSummary = SpendingSummary()
            return
        }
        do {
            let (allSystems, allItems, allServices, doneTasks, allRecords, allContractors) = try session.database.dbQueue.read { db in
                (
                    try System.fetchAll(db, sql: "SELECT * FROM systems"),
                    try Item.fetchAll(db, sql: "SELECT * FROM items"),
                    try Service.fetchAll(db, sql: "SELECT * FROM services"),
                    try MaintenanceTask.fetchAll(db, sql: "SELECT * FROM tasks WHERE status = 'done'"),
                    try ServiceRecord.fetchAll(db, sql: "SELECT * FROM service_records"),
                    try Contractor.fetchAll(db, sql: "SELECT * FROM contractors")
                )
            }
            let systemsByID = Dictionary(uniqueKeysWithValues: allSystems.map { ($0.id, $0) })
            let itemsByID = Dictionary(uniqueKeysWithValues: allItems.map { ($0.id, $0) })
            let servicesByID = Dictionary(uniqueKeysWithValues: allServices.map { ($0.id, $0) })
            let contractorsByID = Dictionary(uniqueKeysWithValues: allContractors.map { ($0.id, $0) })

            let entries = Self.mergeSpendingEntries(
                records: allRecords, doneTasks: doneTasks, items: allItems,
                systemsByID: systemsByID, itemsByID: itemsByID, servicesByID: servicesByID,
                contractorsByID: contractorsByID
            )
            let currentYear = Calendar.current.component(.year, from: Date())
            let totalYear = entries
                .filter { Calendar.current.component(.year, from: $0.date) == currentYear }
                .reduce(0.0) { $0 + $1.cost }
            let totalAll = entries.reduce(0.0) { $0 + $1.cost }
            spendingSummary = SpendingSummary(entries: entries, totalYear: totalYear, totalAll: totalAll)
        } catch {
            spendingSummary = SpendingSummary()
        }
    }

    /// Merges `service_records` (cost>0) + completed tasks (cost>0) + item
    /// purchase costs (cost>0) into one feed, sorted by date desc — matches
    /// the reference's `/api/spending` aggregation exactly (also used by
    /// `loadDashboard()`'s "Spent this year" stat, which the reference
    /// computes identically). A record's/task's system is resolved via
    /// `COALESCE(item.system_id, service.system_id, record.system_id)`,
    /// same fix as `refreshServiceRecords()`/`loadAllRecords()` — see their
    /// doc comments for why a plain `.systemId` isn't reliable.
    private static func mergeSpendingEntries(
        records: [ServiceRecord], doneTasks: [MaintenanceTask], items: [Item],
        systemsByID: [String: System], itemsByID: [String: Item], servicesByID: [String: Service],
        contractorsByID: [String: Contractor]
    ) -> [SpendingEntry] {
        func dateOnly(_ s: String) -> String { String(s.prefix(10)) }

        var entries: [SpendingEntry] = []

        for record in records {
            guard let cost = record.cost, cost > 0 else { continue }
            guard let date = Recurrence.parseDueDate(dateOnly(record.datePerformed)) else { continue }
            let attachedItem = record.itemId.flatMap { itemsByID[$0] }
            let attachedService = record.serviceId.flatMap { servicesByID[$0] }
            guard let systemID = attachedItem?.systemId ?? attachedService?.systemId ?? record.systemId,
                  let systemName = systemsByID[systemID]?.name else { continue }
            entries.append(SpendingEntry(
                type: record.recordType == "purchase" ? .purchase : .record,
                rawID: record.id, title: record.title, cost: cost, date: date,
                systemID: systemID, systemName: systemName,
                itemID: attachedItem?.id, itemName: attachedItem?.name ?? attachedService?.name,
                contractorName: record.contractorId.flatMap { contractorsByID[$0]?.displayName }
            ))
        }

        for task in doneTasks {
            guard let cost = task.cost, cost > 0 else { continue }
            guard let date = Recurrence.parseDueDate(dateOnly(task.dueDate ?? task.updatedAt)) else { continue }
            guard let systemName = systemsByID[task.systemId]?.name else { continue }
            let attachedItem = task.itemId.flatMap { itemsByID[$0] }
            let attachedService = task.serviceId.flatMap { servicesByID[$0] }
            entries.append(SpendingEntry(
                type: .task, rawID: task.id, title: task.title, cost: cost, date: date,
                systemID: task.systemId, systemName: systemName,
                itemID: attachedItem?.id, itemName: attachedItem?.name ?? attachedService?.name,
                contractorName: task.contractorId.flatMap { contractorsByID[$0]?.displayName }
            ))
        }

        for item in items {
            guard let cost = item.cost, cost > 0 else { continue }
            guard let date = Recurrence.parseDueDate(dateOnly(item.installDate ?? item.createdAt)) else { continue }
            guard let systemName = systemsByID[item.systemId]?.name else { continue }
            entries.append(SpendingEntry(
                type: .item, rawID: item.id, title: item.name, cost: cost, date: date,
                systemID: item.systemId, systemName: systemName,
                itemID: item.id, itemName: item.name,
                contractorName: nil
            ))
        }

        return entries.sorted { $0.date > $1.date }
    }

    /// Navigates straight to a system's detail page — used by search
    /// results for any entity, resolving up to its parent system first, and
    /// by the Systems page's per-count deep links (`tab`), matching the
    /// reference's `?tab=items`/`?tab=tasks`/`?tab=services` query params.
    func navigateToSystem(_ id: System.ID, tab: SystemDetailTab? = nil) {
        pushOntoSystemsStack(.system(id: id, tab: tab))
    }

    /// Navigates straight to an item's detail page — used by the global
    /// Items list, a System's Items tab, and global search. Lands on the
    /// same shared Systems stack as `navigateToSystem` (see `SystemsRoute`),
    /// not a separate stack, so there's one consistent drill-down path.
    func navigateToItem(_ id: Item.ID) {
        pushOntoSystemsStack(.item(id: id))
    }

    /// Navigates straight to a service's detail page — same shared Systems
    /// stack as `navigateToSystem`/`navigateToItem`.
    func navigateToService(_ id: Service.ID) {
        pushOntoSystemsStack(.service(id: id))
    }

    /// Navigates straight to a service record's detail page — same shared
    /// Systems stack as `navigateToSystem`/`navigateToItem`.
    func navigateToRecord(_ id: ServiceRecord.ID) {
        pushOntoSystemsStack(.record(id: id))
    }

    /// Navigates straight to a task's detail page — same shared Systems
    /// stack as `navigateToSystem`/`navigateToItem`.
    func navigateToTask(_ id: MaintenanceTask.ID) {
        pushOntoSystemsStack(.task(id: id))
    }

    /// Shared push logic behind every `navigateTo*` method above. When
    /// `.systems` is already the active destination, `SystemsPageView`'s
    /// `NavigationStack` is already mounted, so a direct path assignment
    /// pushes immediately (the pre-existing, correct behavior for in-stack
    /// navigation, e.g. a breadcrumb tap from an already-open detail page).
    ///
    /// When switching in from a *different* destination (Dashboard, global
    /// Items/Services, search — anywhere `SystemsPageView` isn't currently
    /// mounted), `NavigationStack` does not reliably pick up a path it's
    /// handed pre-populated at cold-mount time — confirmed live, not
    /// theoretical: both Dashboard's System cards and the global Items
    /// list's row tap landed on the Systems grid root instead of the
    /// intended destination. Reset the path to empty (so the stack mounts
    /// clean) and push the route on the next run-loop turn, once the stack
    /// actually exists to receive it.
    private func pushOntoSystemsStack(_ route: SystemsRoute) {
        let alreadyOnSystemsStack = selectedDestination == .systems
        selectedDestination = .systems
        if alreadyOnSystemsStack {
            systemsNavigationPath = [route]
        } else {
            systemsNavigationPath = []
            Task { @MainActor [weak self] in
                self?.systemsNavigationPath = [route]
            }
        }
    }

    func performSearch() {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= 2, let session else {
            searchResults = SearchResults()
            return
        }
        let pattern = "%\(query)%"
        do {
            let (systems, tasks, items, services, records, contractors) = try session.database.dbQueue.read { db in
                (
                    try System.fetchAll(
                        db, sql: "SELECT * FROM systems WHERE name LIKE ? OR description LIKE ? ORDER BY name LIMIT 5",
                        arguments: [pattern, pattern]
                    ),
                    try MaintenanceTask.fetchAll(
                        db, sql: "SELECT * FROM tasks WHERE title LIKE ? ORDER BY title LIMIT 5", arguments: [pattern]
                    ),
                    try Item.fetchAll(
                        db, sql: "SELECT * FROM items WHERE name LIKE ? OR make LIKE ? OR model LIKE ? ORDER BY name LIMIT 5",
                        arguments: [pattern, pattern, pattern]
                    ),
                    try Service.fetchAll(
                        db, sql: "SELECT * FROM services WHERE name LIKE ? ORDER BY name LIMIT 5", arguments: [pattern]
                    ),
                    try ServiceRecord.fetchAll(
                        db, sql: "SELECT * FROM service_records WHERE title LIKE ? ORDER BY title LIMIT 5", arguments: [pattern]
                    ),
                    try Contractor.fetchAll(
                        db, sql: "SELECT * FROM contractors WHERE name LIKE ? OR company LIKE ? ORDER BY COALESCE(name, company) LIMIT 5",
                        arguments: [pattern, pattern]
                    )
                )
            }
            // Reference's search dropdown always shows a system-name
            // breadcrumb for Tasks/Items/Services/Records — resolved here
            // the same way TaskWithContext/ItemWithContext do for the global
            // Tasks/Items pages, since none of these rows carry it directly.
            searchResults = SearchResults(
                systems: systems,
                tasks: tasks.map { task in
                    TaskSearchEntry(
                        task: task,
                        systemName: allSystems.first { $0.id == task.systemId }?.name ?? "",
                        itemName: task.itemId.flatMap { fetchItem(id: $0)?.name }
                    )
                },
                items: items.map { item in
                    ItemSearchEntry(item: item, systemName: allSystems.first { $0.id == item.systemId }?.name ?? "")
                },
                services: services.map { service in
                    ServiceSearchEntry(service: service, systemName: allSystems.first { $0.id == service.systemId }?.name ?? "")
                },
                records: records.map { record in
                    let systemName = record.systemId.flatMap { id in allSystems.first { $0.id == id }?.name } ?? ""
                    let contextName = record.itemId.flatMap { fetchItem(id: $0)?.name }
                        ?? record.serviceId.flatMap { fetchService(id: $0)?.name }
                    return RecordSearchEntry(record: record, systemName: systemName, contextName: contextName)
                },
                contractors: contractors
            )
        } catch {
            searchResults = SearchResults()
        }
    }

    func clearSearch() {
        searchQuery = ""
        searchResults = SearchResults()
    }

    private func emptyToNil(_ s: String) -> String? {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func resolveAndOpen() {
        guard let bookmarkData = UserDefaults.standard.data(forKey: bookmarkKey) else {
            state = .needsFolder
            return
        }
        state = .opening
        do {
            var isStale = false
            let url = try URL(
                resolvingBookmarkData: bookmarkData, options: .withSecurityScope,
                relativeTo: nil, bookmarkDataIsStale: &isStale
            )
            guard url.startAccessingSecurityScopedResource() else {
                state = .failed("Couldn't access the chosen folder. Try choosing it again.")
                return
            }
            open(folderURL: url)
        } catch {
            state = .failed("Couldn't open the database: \(userFacingDescription(of: error))")
        }
    }

    /// Opens the database in `folderURL`, which the caller has already made
    /// accessible. Split out of `resolveAndOpen()` so app tests can open a
    /// temporary folder without a bookmark.
    func open(folderURL url: URL) {
        state = .opening
        accessedFolderURL = url
        do {
            let newSession = try DatabaseSession.open(folderURL: url, deviceName: deviceName)
            session = newSession
            warnings = newSession.warnings
            try refreshHomes()
            refreshAllSystems()
            refreshContractors()
            state = .ready
            startRemindersSync()
        } catch {
            state = .failed("Couldn't open the database: \(userFacingDescription(of: error))")
        }
    }

    private func refreshHomes() throws {
        guard let session else { return }
        homes = try session.database.dbQueue.read { db in
            try Home.fetchAll(db, sql: "SELECT * FROM homes ORDER BY name")
        }
    }

    private func refreshAllSystems() {
        guard let session else {
            allSystems = []
            selectSystem(nil)
            return
        }
        allSystems = (try? session.database.dbQueue.read { db in
            try System.fetchAll(db, sql: "SELECT * FROM systems ORDER BY name")
        }) ?? []
        if let selectedSystemID, !allSystems.contains(where: { $0.id == selectedSystemID }) {
            selectSystem(nil)
        }
    }

    private func refreshTasks() {
        guard let session, let systemID = selectedSystemID else {
            tasks = []
            return
        }
        tasks = (try? session.database.dbQueue.read { db in
            try MaintenanceTask.fetchAll(
                db, sql: "SELECT * FROM tasks WHERE system_id = ? ORDER BY due_date IS NULL, due_date",
                arguments: [systemID]
            )
        }) ?? []
    }

    private func refreshItems() {
        guard let session, let systemID = selectedSystemID else {
            items = []
            return
        }
        items = (try? session.database.dbQueue.read { db in
            try Item.fetchAll(db, sql: "SELECT * FROM items WHERE system_id = ? ORDER BY name", arguments: [systemID])
        }) ?? []
    }

    private func refreshServices() {
        guard let session, let systemID = selectedSystemID else {
            services = []
            return
        }
        services = (try? session.database.dbQueue.read { db in
            try Service.fetchAll(db, sql: "SELECT * FROM services WHERE system_id = ? ORDER BY name", arguments: [systemID])
        }) ?? []
    }

    /// A record "belongs to" a system if its own `system_id` matches, *or*
    /// if it's attached to an item/service that belongs to that system —
    /// matching the reference's own resolution (`COALESCE(i.system_id,
    /// sv.system_id, sr.system_id)`, see `app/api/spending/route.ts`).
    /// A plain `WHERE system_id = ?` (the previous query here) silently
    /// dropped every record whose own `system_id` is null but which is
    /// attached to an item/service — confirmed against real imported data,
    /// not hypothetical: this hid item/service-attached records from every
    /// per-system Records tab (System/Item/Service detail all read from
    /// this same cache).
    private func refreshServiceRecords() {
        guard let session, let systemID = selectedSystemID else {
            serviceRecords = []
            return
        }
        serviceRecords = (try? session.database.dbQueue.read { db in
            try ServiceRecord.fetchAll(
                db, sql: """
                    SELECT sr.* FROM service_records sr
                    LEFT JOIN items i ON i.id = sr.item_id
                    LEFT JOIN services sv ON sv.id = sr.service_id
                    WHERE COALESCE(i.system_id, sv.system_id, sr.system_id) = ?
                    ORDER BY sr.date_performed DESC
                    """,
                arguments: [systemID]
            )
        }) ?? []
    }

    private func refreshContractors() {
        guard let session else {
            contractors = []
            return
        }
        contractors = (try? session.database.dbQueue.read { db in
            try Contractor.fetchAll(db, sql: "SELECT * FROM contractors ORDER BY COALESCE(name, company)")
        }) ?? []
    }

    private func closeSession() {
        stopRemindersSync()
        session?.close()
        session = nil
        accessedFolderURL?.stopAccessingSecurityScopedResource()
        accessedFolderURL = nil
        allSystems = []
        selectedSystemID = nil
        tasks = []
        allTasksWithContext = []
        items = []
        allItemsWithContext = []
        services = []
        serviceRecords = []
        contractors = []
        systemsNavigationPath = []
        searchQuery = ""
        searchResults = SearchResults()
    }
}

// MARK: - Reminders sync

/// Where Reminders sync stands, for the Settings window.
enum RemindersSyncStatus: Equatable {
    case off
    case denied
    case syncing
    /// When, and what the sync changed ("" when nothing).
    case synced(Date, summary: String)
    case failed(String)
}

/// Syncs upcoming tasks and due service records with HomeLog's list in Apple
/// Reminders (docs/plans/reminders-sync.md). The rules are
/// `ReminderSync` (HomeLogCore); EventKit is `RemindersStore`. A sync is
/// scheduled — debounced, so a burst of changes makes one sync — after any
/// committed change to tasks, records or their parents, when the app becomes
/// active, and when Reminders reports a change. Turning sync off leaves the
/// list as it is.
extension AppModel {
    /// Per Mac (`UserDefaults`), since Reminders access is per Mac.
    static let remindersEnabledKey = "remindersSyncEnabled"
    /// Per Mac: an `EKSource` identifier; empty means the default account.
    static let remindersAccountKey = "remindersAccountID"
    /// In the database's `settings` table: it's a data preference.
    static let reminderLeadDaysSettingKey = "reminder_lead_days"

    private var remindersSyncEnabled: Bool {
        remindersSyncAvailable && UserDefaults.standard.bool(forKey: Self.remindersEnabledKey)
    }

    /// Called once the database is open.
    fileprivate func startRemindersSync() {
        guard remindersSyncAvailable, let session else { return }
        loadReminderLeadDays()
        syncedTablesObservation = SyncedTablesObservation(database: session.database) { [weak self] in
            Task { @MainActor in self?.scheduleRemindersSync() }
        }
        remindersChangeWatcher = RemindersStore.ChangeWatcher { [weak self] in
            Task { @MainActor in self?.scheduleRemindersSync() }
        }
        scheduleRemindersSync(after: .zero)
    }

    fileprivate func stopRemindersSync() {
        remindersSyncTimer?.cancel()
        remindersSyncTimer = nil
        syncedTablesObservation?.cancel()
        syncedTablesObservation = nil
        remindersChangeWatcher = nil
    }

    /// Debounced: restarts the wait on every call.
    func scheduleRemindersSync(after delay: Duration = .seconds(1.5)) {
        guard remindersSyncEnabled, session != nil else {
            if !remindersSyncEnabled { remindersStatus = .off }
            return
        }
        remindersSyncTimer?.cancel()
        remindersSyncTimer = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await self?.syncRemindersNow()
        }
    }

    /// Settings' Sync Now, and every scheduled sync.
    func syncRemindersNow() async {
        guard remindersSyncEnabled, session != nil else {
            remindersStatus = .off
            return
        }
        guard !remindersSyncRunning else {
            remindersSyncPending = true
            return
        }
        remindersSyncRunning = true
        defer { remindersSyncRunning = false }

        var access = RemindersStore.access()
        if access == .notDetermined {
            // Each Debug rebuild resets the permission; ask again.
            access = await RemindersStore.requestAccess()
        }
        guard access == .granted else {
            remindersStatus = .denied
            return
        }

        remindersStatus = .syncing
        let accountID = UserDefaults.standard.string(forKey: Self.remindersAccountKey).flatMap { $0.isEmpty ? nil : $0 }
        do {
            var total = RemindersStore.Outcome()
            // A second pass picks up what applying completions changed (e.g.
            // a repeating task's next occurrence needs its own reminder).
            for _ in 0..<2 {
                let outcome = try await RemindersStore.sync(
                    items: try remindersSyncItems(), accountID: accountID, leadDays: reminderLeadDays, now: Date()
                )
                total.created += outcome.created
                total.updated += outcome.updated
                total.deleted += outcome.deleted
                total.taskChanges += outcome.taskChanges
                guard !outcome.taskChanges.isEmpty else { break }
                applyReminderTaskChanges(outcome.taskChanges)
            }
            remindersStatus = .synced(Date(), summary: Self.summary(of: total))
        } catch {
            remindersStatus = .failed(userFacingDescription(of: error))
        }

        if remindersSyncPending {
            remindersSyncPending = false
            scheduleRemindersSync()
        }
    }

    /// App activation and Sync Now: fetch from the Reminders server first,
    /// so changes made on another device are seen (the fetch's result
    /// arrives via the change watcher, which schedules a follow-up sync).
    func refreshRemindersAndSync() {
        guard remindersSyncEnabled else { return }
        remindersChangeWatcher?.refresh()
        scheduleRemindersSync()
    }

    /// "2 added, 1 updated, 1 task completed from Reminders" — "" when the
    /// sync changed nothing.
    private static func summary(of outcome: RemindersStore.Outcome) -> String {
        let completed = outcome.taskChanges.filter(\.done).count
        let reopened = outcome.taskChanges.count - completed
        let parts: [String?] = [
            outcome.created > 0 ? "\(outcome.created) added" : nil,
            outcome.updated > 0 ? "\(outcome.updated) updated" : nil,
            outcome.deleted > 0 ? "\(outcome.deleted) removed" : nil,
            completed > 0 ? "\(completed) task\(completed == 1 ? "" : "s") completed from Reminders" : nil,
            reopened > 0 ? "\(reopened) task\(reopened == 1 ? "" : "s") reopened from Reminders" : nil,
        ]
        return parts.compactMap { $0 }.joined(separator: ", ")
    }

    /// Settings toggled sync or changed the account.
    func remindersSettingsChanged() {
        if remindersSyncEnabled {
            scheduleRemindersSync(after: .zero)
        } else {
            remindersSyncTimer?.cancel()
            remindersStatus = .off
        }
    }

    func setReminderLeadDays(_ days: Int) {
        guard let session else { return }
        let days = max(0, days)
        do {
            try session.database.dbQueue.write { db in
                try Setting(key: Self.reminderLeadDaysSettingKey, value: String(days)).save(db)
            }
            reminderLeadDays = days
            scheduleRemindersSync()
        } catch {
            writeError = "Couldn't save: \(userFacingDescription(of: error))"
        }
    }

    private func loadReminderLeadDays() {
        guard let session else { return }
        let stored = try? session.database.dbQueue.read { db in
            try Setting.fetchOne(db, key: Self.reminderLeadDaysSettingKey)
        }
        reminderLeadDays = stored.flatMap { Int($0.value) } ?? ReminderSync.defaultLeadDays
    }

    /// Every task (done ones too, so a reminder's completion can sync back)
    /// and the due service records, as the Tasks page and Dashboard resolve
    /// them. Notes have imported HTML stripped.
    func remindersSyncItems() throws -> [ReminderSync.Item] {
        guard let session else { return [] }
        let (tasks, records) = try session.database.dbQueue.read { db in
            (
                try MaintenanceTask.fetchAll(db),
                try ServiceRecord.fetchAll(db, sql: "SELECT * FROM service_records ORDER BY date_performed DESC")
            )
        }
        let taskItems = tasks.map { task in
            ReminderSync.Item(
                kind: .task, id: task.id, title: task.title,
                notes: task.description?.strippingHTMLForPreview(), dueDate: task.dueDate,
                isDone: task.status == "done", repeatInterval: task.repeatInterval
            )
        }
        let recordItems = Self.latestDueServiceRecords(from: records).map { record in
            ReminderSync.Item(
                kind: .record, id: record.id, title: record.title,
                notes: record.description?.strippingHTMLForPreview(), dueDate: record.nextDueDate,
                isDone: false, repeatInterval: record.repeatInterval
            )
        }
        return taskItems + recordItems
    }

    /// Completion changed in Reminders: complete or undo the task exactly as
    /// checking it in HomeLog would (roll-forward included).
    private func applyReminderTaskChanges(_ changes: [RemindersStore.TaskChange]) {
        guard let session else { return }
        for change in changes {
            guard let task = try? session.database.dbQueue.read({ db in try MaintenanceTask.fetchOne(db, key: change.taskID) }),
                  (task.status == "done") != change.done else { continue }
            toggleTaskStatus(task)
        }
    }
}
