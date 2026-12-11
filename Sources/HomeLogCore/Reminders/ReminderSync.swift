import Foundation

/// The rules for syncing HomeLog with its list in Apple Reminders
/// (docs/plans/reminders-sync.md) — pure planning, no EventKit, so every
/// rule is unit-tested. The app reads the list, calls `plan`, and applies the
/// actions.
///
/// - Upcoming tasks and due service records each get a reminder: title,
///   notes, due date, and an alert `leadDays` before.
/// - Each reminder's URL links it to its task or record and records the
///   completion state HomeLog last wrote, so a change made in Reminders can
///   be told apart from one made in HomeLog.
/// - Tasks are two-way for completion; everything else flows from HomeLog.
/// - A checked-off record reminder is left alone until the record is
///   superseded (deviation decision (a)).
/// - Reminders HomeLog didn't create (no `homelog://` link) are ignored.
public enum ReminderSync {
    public enum Kind: String, Sendable {
        case task, record
    }

    /// `homelog://<kind>/<id>?done=<0|1>`, stored in the reminder's URL.
    public struct Link: Equatable, Sendable {
        public var kind: Kind
        public var id: String
        /// The completion state HomeLog last wrote to the reminder.
        public var lastWrittenDone: Bool

        public init(kind: Kind, id: String, lastWrittenDone: Bool) {
            self.kind = kind
            self.id = id
            self.lastWrittenDone = lastWrittenDone
        }

        public init?(url: URL) {
            guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  components.scheme == "homelog",
                  let kind = components.host.flatMap(Kind.init(rawValue:)) else { return nil }
            let id = String(components.path.dropFirst())
            guard !id.isEmpty, !id.contains("/") else { return nil }
            self.init(
                kind: kind, id: id,
                lastWrittenDone: components.queryItems?.first { $0.name == "done" }?.value == "1"
            )
        }

        public var url: URL {
            var components = URLComponents()
            components.scheme = "homelog"
            components.host = kind.rawValue
            components.path = "/" + id
            components.queryItems = [URLQueryItem(name: "done", value: lastWrittenDone ? "1" : "0")]
            return components.url!
        }
    }

    /// A due date as HomeLog stores it: date only (an all-day reminder) or
    /// with a local time.
    public struct Due: Equatable, Sendable {
        public var year: Int
        public var month: Int
        public var day: Int
        public var hour: Int?
        public var minute: Int?

        public init(year: Int, month: Int, day: Int, hour: Int? = nil, minute: Int? = nil) {
            self.year = year
            self.month = month
            self.day = day
            self.hour = hour
            self.minute = minute
        }

        /// Parses `YYYY-MM-DD` or `YYYY-MM-DDTHH:MM` (`tasks.due_date`,
        /// `service_records.next_due_date`).
        public init?(_ stored: String) {
            let parts = stored.split(separator: "T", maxSplits: 1)
            let date = parts[0].split(separator: "-").compactMap { Int($0) }
            guard date.count == 3 else { return nil }
            var hour: Int?
            var minute: Int?
            if parts.count > 1 {
                let time = parts[1].split(separator: ":").compactMap { Int($0) }
                guard time.count >= 2 else { return nil }
                hour = time[0]
                minute = time[1]
            }
            self.init(year: date[0], month: date[1], day: date[2], hour: hour, minute: minute)
        }

        public var hasTime: Bool { hour != nil }
    }

    /// A task or due service record HomeLog wants in Reminders. For tasks,
    /// pass every upcoming task plus any done task a reminder still links
    /// to (so completion can sync both ways).
    public struct Item: Equatable, Sendable {
        public var kind: Kind
        public var id: String
        public var title: String
        public var notes: String?
        public var dueDate: String?
        public var isDone: Bool
        /// The stored `repeat_interval` (e.g. `3-months`), if it repeats.
        public var repeatInterval: String?

        public init(
            kind: Kind, id: String, title: String, notes: String?, dueDate: String?, isDone: Bool,
            repeatInterval: String? = nil
        ) {
            self.kind = kind
            self.id = id
            self.title = title
            self.notes = notes
            self.dueDate = dueDate
            self.isDone = isDone
            self.repeatInterval = repeatInterval
        }
    }

    /// A reminder's alert. HomeLog only writes `.relative`: an absolute
    /// alert is stored as a UTC moment, which the iPhone shows with
    /// "(… GMT)" beside it.
    public enum Alert: Equatable, Sendable {
        /// Seconds from the due date (negative: before). For an all-day due
        /// date, from its midnight.
        case relative(TimeInterval)
        /// Any alert HomeLog doesn't write (absolute, location…) — never
        /// matches, so it gets replaced.
        case other
    }

    /// What a reminder says, in a form both sides can compare.
    public struct Content: Equatable, Sendable {
        public var title: String
        public var notes: String?
        public var due: Due?
        /// The first alert; nil for none.
        public var alert: Alert?
        public var isCompleted: Bool
        public var url: URL?
        /// For a due date with a time: the time zone that time is in. Nil
        /// for all-day dates. Without it, a CalDAV account stores the time
        /// as UTC and the iPhone shows "(… GMT)" beside it.
        public var dueTimeZoneID: String?

        public init(
            title: String, notes: String?, due: Due?, alert: Alert?, isCompleted: Bool, url: URL?,
            dueTimeZoneID: String? = nil
        ) {
            self.title = title
            self.notes = notes
            self.due = due
            self.alert = alert
            self.isCompleted = isCompleted
            self.url = url
            self.dueTimeZoneID = dueTimeZoneID
        }
    }

    /// A reminder found in HomeLog's list.
    public struct Existing: Equatable, Sendable {
        /// EventKit's `calendarItemIdentifier` — only used to address the
        /// reminder within this run, never stored.
        public var reminderID: String
        public var content: Content

        public init(reminderID: String, content: Content) {
            self.reminderID = reminderID
            self.content = content
        }
    }

    public enum Action: Equatable, Sendable {
        case create(Content)
        case update(reminderID: String, Content)
        case delete(reminderID: String)
        /// Completion changed in Reminders: apply it to the task (with
        /// roll-forward or undo, as checking it in HomeLog would).
        case setTaskDone(taskID: String, done: Bool)
    }

    /// The default alert lead time, in days (the reference's
    /// `caldav_reminder_days` default).
    public static let defaultLeadDays = 1
    /// The local time of an all-day reminder's alert (Reminders' own default).
    public static let allDayAlertHour = 9

    public static func plan(
        items: [Item], reminders: [Existing], leadDays: Int,
        now: Date, calendar: Calendar = .current
    ) -> [Action] {
        let lead = max(0, leadDays)
        var actions: [Action] = []
        var itemsByKey: [String: Item] = [:]
        for item in items { itemsByKey[key(item.kind, item.id)] = item }

        var linkedKeys: Set<String> = []
        for reminder in reminders {
            guard let url = reminder.content.url, let link = Link(url: url) else { continue }
            let itemKey = key(link.kind, link.id)
            // Only the first reminder per task/record is kept.
            guard linkedKeys.insert(itemKey).inserted else {
                actions.append(.delete(reminderID: reminder.reminderID))
                continue
            }
            guard let item = itemsByKey[itemKey] else {
                actions.append(.delete(reminderID: reminder.reminderID))
                continue
            }

            var desiredDone = item.isDone
            switch link.kind {
            case .record:
                // Checked off in Reminders: leave it until superseded.
                if reminder.content.isCompleted { continue }
                desiredDone = false
            case .task:
                let doneInReminders = reminder.content.isCompleted
                if doneInReminders != link.lastWrittenDone {
                    // Changed in Reminders since HomeLog last wrote it.
                    if item.isDone != doneInReminders {
                        actions.append(.setTaskDone(taskID: item.id, done: doneInReminders))
                    }
                    desiredDone = doneInReminders
                }
            }

            let desired = content(for: item, done: desiredDone, leadDays: lead, now: now, calendar: calendar)
            if needsUpdate(reminder.content, to: desired.content, alarmIsPast: desired.alarmIsPast) {
                actions.append(.update(reminderID: reminder.reminderID, desired.content))
            }
        }

        for item in items where !linkedKeys.contains(key(item.kind, item.id)) {
            // Done tasks never get a new reminder; deleted ones are recreated.
            if item.kind == .task && item.isDone { continue }
            let desired = content(for: item, done: false, leadDays: lead, now: now, calendar: calendar)
            actions.append(.create(desired.content))
        }
        return actions
    }

    /// Title prefix for a repeating task or record, so repeats show in the
    /// list. (Reminders' own repeat isn't used: checking one off moves the
    /// same reminder to the next date instead of completing it, so the
    /// completion would never reach HomeLog.)
    public static let repeatMarker = "↻ "

    /// The reminder HomeLog wants for `item`. The alert is dropped once
    /// completed, and when its time has already passed — it would fire as
    /// soon as it's created.
    static func content(
        for item: Item, done: Bool, leadDays: Int, now: Date, calendar: Calendar
    ) -> (content: Content, alarmIsPast: Bool) {
        let due = item.dueDate.flatMap(Due.init)
        var alert: Alert?
        var alarmIsPast = false
        if let due, !done, let alarmDate = alarmDate(for: due, leadDays: leadDays, calendar: calendar) {
            if alarmDate > now {
                alert = .relative(alertOffset(for: due, leadDays: leadDays))
            } else {
                alarmIsPast = true
            }
        }

        let repeats = Recurrence.describeInterval(item.repeatInterval)
        let title = repeats.isEmpty ? item.title : repeatMarker + item.title
        let parts = [item.notes, repeats.isEmpty ? nil : "Repeats: \(repeats)"]
            .compactMap { $0.flatMap { $0.isEmpty ? nil : $0 } }
        let notes = parts.isEmpty ? nil : parts.joined(separator: "\n\n")

        let link = Link(kind: item.kind, id: item.id, lastWrittenDone: done)
        return (
            Content(
                title: title, notes: notes, due: due, alert: alert, isCompleted: done, url: link.url,
                dueTimeZoneID: due?.hasTime == true ? calendar.timeZone.identifier : nil
            ),
            alarmIsPast
        )
    }

    /// Seconds from the due date to the alert: `leadDays` days before the
    /// due time, or for an all-day date (measured from its midnight) at
    /// 9:00. Fixed seconds — EventKit's relative alerts are — so an alert
    /// that spans a daylight-saving change lands an hour off.
    static func alertOffset(for due: Due, leadDays: Int) -> TimeInterval {
        let days = TimeInterval(-leadDays * 86_400)
        return due.hasTime ? days : days + TimeInterval(allDayAlertHour * 3_600)
    }

    /// When the alert fires, in calendar arithmetic — only used to decide
    /// whether it has already passed.
    static func alarmDate(for due: Due, leadDays: Int, calendar: Calendar) -> Date? {
        let dueComponents = DateComponents(
            year: due.year, month: due.month, day: due.day,
            hour: due.hour ?? allDayAlertHour, minute: due.minute ?? 0
        )
        guard let dueDate = calendar.date(from: dueComponents) else { return nil }
        return calendar.date(byAdding: .day, value: -leadDays, to: dueDate)
    }

    /// Whether `existing` differs from `desired` in anything HomeLog owns.
    /// With a past alert, whatever alert the reminder has is accepted, so a
    /// reminder isn't rewritten just because its alert time has gone by.
    static func needsUpdate(_ existing: Content, to desired: Content, alarmIsPast: Bool) -> Bool {
        if existing.title != desired.title { return true }
        if (existing.notes ?? "") != (desired.notes ?? "") { return true }
        if existing.due != desired.due { return true }
        // Also rewrites reminders created before due times carried their
        // zone, so their "(… GMT)" goes away.
        if existing.dueTimeZoneID != desired.dueTimeZoneID { return true }
        if existing.isCompleted != desired.isCompleted { return true }
        if existing.url != desired.url { return true }
        // Also replaces the absolute alerts HomeLog wrote before 2026-10-01.
        if !alarmIsPast && existing.alert != desired.alert { return true }
        return false
    }

    private static func key(_ kind: Kind, _ id: String) -> String {
        "\(kind.rawValue)/\(id)"
    }
}
