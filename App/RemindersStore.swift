import EventKit
import Foundation
import HomeLogCore

/// HomeLog's side of Apple Reminders (EventKit): finds or creates HomeLog's
/// list, reads it, and applies `ReminderSync`'s plan.
///
/// Everything here is `nonisolated`, creates its own `EKEventStore`, and
/// passes only Sendable values in and out: EventKit calls its fetch
/// completion on a background queue, and a closure written in a @MainActor
/// context would inherit main-actor isolation and trap at runtime (found in
/// the prototype).
enum RemindersStore {
    enum Access: Sendable, Equatable {
        case granted, denied, notDetermined
    }

    struct Account: Sendable, Equatable, Identifiable {
        let id: String
        let title: String
    }

    struct TaskChange: Sendable {
        let taskID: String
        let done: Bool
    }

    struct Outcome: Sendable {
        /// Completion changes made in Reminders, for HomeLog to apply.
        var taskChanges: [TaskChange] = []
        var created = 0
        var updated = 0
        var deleted = 0
    }

    enum StoreError: LocalizedError {
        case noAccount
        case notFound

        var errorDescription: String? {
            switch self {
            case .noAccount: "No Reminders account is set up on this Mac."
            case .notFound: "A reminder disappeared while syncing."
            }
        }
    }

    /// "HomeLog Dev" for Debug builds, so development never touches the
    /// real list.
    #if DEBUG
    nonisolated static let listName = "HomeLog Dev"
    #else
    nonisolated static let listName = "HomeLog"
    #endif

    /// Keeps a store alive to hear about Reminders changes — made in the
    /// Reminders app or synced from another device — while HomeLog runs.
    /// HomeLog's own saves trigger it too; the sync that follows finds
    /// nothing to do and saves nothing, so it settles.
    final class ChangeWatcher {
        private let store = EKEventStore()
        private var token: NSObjectProtocol?

        init(onChange: @escaping @Sendable () -> Void) {
            token = NotificationCenter.default.addObserver(
                forName: .EKEventStoreChanged, object: store, queue: nil
            ) { _ in onChange() }
        }

        /// Asks EventKit to fetch from the account's server now. A CalDAV
        /// account is otherwise only fetched on macOS's own schedule, so a
        /// reminder checked off on the phone can stay invisible here for a
        /// long time. New data arrives later, as `EKEventStoreChanged`.
        func refresh() {
            store.refreshSourcesIfNecessary()
        }

        deinit {
            if let token { NotificationCenter.default.removeObserver(token) }
        }
    }

    nonisolated static func access() -> Access {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess: .granted
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    /// Shows macOS's one-time prompt if access hasn't been decided. Each
    /// Debug rebuild resets the decision, so callers ask whenever it isn't
    /// `.granted` rather than assume.
    nonisolated static func requestAccess() async -> Access {
        do {
            return try await EKEventStore().requestFullAccessToReminders() ? .granted : .denied
        } catch {
            return .denied
        }
    }

    /// Reminders accounts on this Mac, the default one first.
    nonisolated static func accounts() -> [Account] {
        let store = EKEventStore()
        let defaultID = store.defaultCalendarForNewReminders()?.source.sourceIdentifier
        let sources = store.sources.filter { !$0.calendars(for: .reminder).isEmpty }
        return sources
            .sorted { ($0.sourceIdentifier == defaultID ? 0 : 1, $0.title) < ($1.sourceIdentifier == defaultID ? 0 : 1, $1.title) }
            .map { Account(id: $0.sourceIdentifier, title: $0.title) }
    }

    nonisolated static func defaultAccountTitle() -> String? {
        EKEventStore().defaultCalendarForNewReminders()?.source.title
    }

    /// One sync pass: read the list (creating it in `accountID`, or the
    /// default account, if it doesn't exist), plan, and apply. Task
    /// completion changes come back for HomeLog to apply.
    nonisolated static func sync(
        items: [ReminderSync.Item], accountID: String?, leadDays: Int, now: Date
    ) async throws -> Outcome {
        let store = EKEventStore()
        // See ChangeWatcher.refresh(): whatever the server has beyond what's
        // cached arrives as a change notification and a follow-up sync.
        store.refreshSourcesIfNecessary()
        let list = try findOrCreateList(in: store, accountID: accountID)
        let existing = await fetchExisting(in: store, list: list)
        let actions = ReminderSync.plan(items: items, reminders: existing, leadDays: leadDays, now: now)

        var outcome = Outcome()
        for action in actions {
            switch action {
            case .create(let content):
                let reminder = EKReminder(eventStore: store)
                reminder.calendar = list
                write(content, to: reminder)
                try store.save(reminder, commit: false)
                outcome.created += 1
            case .update(let reminderID, let content):
                guard let reminder = store.calendarItem(withIdentifier: reminderID) as? EKReminder else {
                    throw StoreError.notFound
                }
                write(content, to: reminder)
                try store.save(reminder, commit: false)
                outcome.updated += 1
            case .delete(let reminderID):
                if let reminder = store.calendarItem(withIdentifier: reminderID) as? EKReminder {
                    try store.remove(reminder, commit: false)
                    outcome.deleted += 1
                }
            case .setTaskDone(let taskID, let done):
                outcome.taskChanges.append(TaskChange(taskID: taskID, done: done))
            }
        }
        // Commit only real changes: a commit posts EKEventStoreChanged, which
        // schedules another sync — an empty one must not, or syncs would
        // never settle.
        if outcome.created + outcome.updated + outcome.deleted > 0 {
            try store.commit()
        }
        return outcome
    }

    /// HomeLog's list in the chosen account. A list with the same name in
    /// another account is left alone (e.g. after switching accounts).
    private nonisolated static func findOrCreateList(in store: EKEventStore, accountID: String?) throws -> EKCalendar {
        let source: EKSource
        if let accountID, let chosen = store.sources.first(where: { $0.sourceIdentifier == accountID }) {
            source = chosen
        } else if let fallback = store.defaultCalendarForNewReminders()?.source {
            source = fallback
        } else {
            throw StoreError.noAccount
        }
        if let existing = store.calendars(for: .reminder)
            .first(where: { $0.title == listName && $0.source.sourceIdentifier == source.sourceIdentifier }) {
            return existing
        }
        let list = EKCalendar(for: .reminder, eventStore: store)
        list.title = listName
        list.source = source
        try store.saveCalendar(list, commit: true)
        return list
    }

    private nonisolated static func fetchExisting(in store: EKEventStore, list: EKCalendar) async -> [ReminderSync.Existing] {
        let predicate = store.predicateForReminders(in: [list])
        return await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                let existing = (reminders ?? []).map { reminder in
                    ReminderSync.Existing(reminderID: reminder.calendarItemIdentifier, content: read(reminder))
                }
                continuation.resume(returning: existing)
            }
        }
    }

    private nonisolated static func read(_ reminder: EKReminder) -> ReminderSync.Content {
        let due = reminder.dueDateComponents.flatMap { components -> ReminderSync.Due? in
            guard let year = components.year, let month = components.month, let day = components.day else { return nil }
            return ReminderSync.Due(year: year, month: month, day: day, hour: components.hour, minute: components.minute)
        }
        let alert = reminder.alarms?.first.map { alarm -> ReminderSync.Alert in
            alarm.absoluteDate == nil && alarm.structuredLocation == nil ? .relative(alarm.relativeOffset) : .other
        }
        return ReminderSync.Content(
            title: reminder.title ?? "", notes: reminder.notes, due: due, alert: alert,
            isCompleted: reminder.isCompleted, url: reminder.url,
            dueTimeZoneID: due?.hasTime == true ? reminder.dueDateComponents?.timeZone?.identifier : nil
        )
    }

    private nonisolated static func write(_ content: ReminderSync.Content, to reminder: EKReminder) {
        reminder.title = content.title
        reminder.notes = content.notes
        reminder.url = content.url
        // Without a time zone, a CalDAV account stores times as UTC and the
        // iPhone shows "(… GMT)" beside them — for the reminder itself
        // (prototype finding) and for a due date with a time (found in
        // production: the components need their own zone).
        reminder.timeZone = TimeZone.current
        if let due = content.due {
            var components = DateComponents(year: due.year, month: due.month, day: due.day)
            components.hour = due.hour
            components.minute = due.minute
            if due.hasTime {
                components.timeZone = content.dueTimeZoneID.flatMap(TimeZone.init(identifier:)) ?? .current
            }
            reminder.dueDateComponents = components
        } else {
            reminder.dueDateComponents = nil
        }
        for alarm in reminder.alarms ?? [] {
            reminder.removeAlarm(alarm)
        }
        // Relative to the due date, not an absolute moment: an absolute
        // alert is stored as UTC and the iPhone shows "(… GMT)" beside it
        // (found in production, confirmed in the server's export).
        if case .relative(let offset) = content.alert {
            reminder.addAlarm(EKAlarm(relativeOffset: offset))
        }
        reminder.isCompleted = content.isCompleted
    }
}
