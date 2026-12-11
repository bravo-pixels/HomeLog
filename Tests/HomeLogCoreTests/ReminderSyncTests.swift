import Foundation
import Testing
@testable import HomeLogCore

@Suite struct ReminderSyncTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }()

    /// 2026-10-01 12:00 in Los Angeles.
    private static let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 1, hour: 12))!

    private static func task(
        _ id: String, due: String? = "2026-10-10", done: Bool = false, title: String? = nil,
        notes: String? = nil, repeats: String? = nil
    ) -> ReminderSync.Item {
        ReminderSync.Item(
            kind: .task, id: id, title: title ?? "Task \(id)", notes: notes, dueDate: due, isDone: done,
            repeatInterval: repeats
        )
    }

    private static func record(_ id: String, due: String = "2026-10-20", repeats: String? = nil) -> ReminderSync.Item {
        ReminderSync.Item(
            kind: .record, id: id, title: "Record \(id)", notes: "Filter", dueDate: due, isDone: false,
            repeatInterval: repeats
        )
    }

    private static func plan(_ items: [ReminderSync.Item], _ reminders: [ReminderSync.Existing] = [], lead: Int = 1) -> [ReminderSync.Action] {
        ReminderSync.plan(items: items, reminders: reminders, leadDays: lead, now: now, calendar: calendar)
    }

    /// The reminder HomeLog would write for `item` (as if done = `done`),
    /// optionally then changed by the user in Reminders.
    private static func existing(
        _ item: ReminderSync.Item, id: String = "R1", done: Bool? = nil,
        completedInReminders: Bool? = nil, edit: (inout ReminderSync.Content) -> Void = { _ in }
    ) -> ReminderSync.Existing {
        var content = ReminderSync.content(
            for: item, done: done ?? item.isDone, leadDays: 1, now: now, calendar: calendar
        ).content
        if let completedInReminders { content.isCompleted = completedInReminders }
        edit(&content)
        return ReminderSync.Existing(reminderID: id, content: content)
    }

    /// An alert `days` before the due date, plus `hours` (all-day dates are
    /// measured from midnight, so 9:00 the day before is `-1 day + 9 h`).
    private static func before(days: Int, plusHours hours: Int = 0) -> ReminderSync.Alert {
        .relative(TimeInterval(-days * 86_400 + hours * 3_600))
    }

    // MARK: - Link and due parsing

    @Test func linkRoundTrips() throws {
        let link = ReminderSync.Link(kind: .task, id: "A-1", lastWrittenDone: true)
        #expect(link.url.absoluteString == "homelog://task/A-1?done=1")
        #expect(ReminderSync.Link(url: link.url) == link)
        #expect(ReminderSync.Link(url: try #require(URL(string: "homelog://record/r9?done=0")))
            == ReminderSync.Link(kind: .record, id: "r9", lastWrittenDone: false))
    }

    @Test func foreignOrMalformedURLsAreNotLinks() throws {
        for string in ["https://example.com/task/1", "homelog://note/1?done=0", "homelog://task/?done=0", "homelog://task/a/b"] {
            #expect(ReminderSync.Link(url: try #require(URL(string: string))) == nil, "\(string)")
        }
    }

    @Test func dueParsesDateAndDateTime() {
        #expect(ReminderSync.Due("2026-10-10") == ReminderSync.Due(year: 2026, month: 10, day: 10))
        #expect(ReminderSync.Due("2026-10-10T14:30") == ReminderSync.Due(year: 2026, month: 10, day: 10, hour: 14, minute: 30))
        #expect(ReminderSync.Due("someday") == nil)
    }

    // MARK: - Creating

    @Test func upcomingTaskGetsReminderWithAlertOneDayBefore() {
        let actions = Self.plan([Self.task("t1")])
        #expect(actions == [.create(ReminderSync.Content(
            title: "Task t1", notes: nil, due: ReminderSync.Due(year: 2026, month: 10, day: 10),
            alert: Self.before(days: 1, plusHours: 9), isCompleted: false,
            url: URL(string: "homelog://task/t1?done=0")
        ))])
    }

    @Test func timedTaskAlertKeepsItsTimeAndLeadDays() {
        let actions = Self.plan([Self.task("t1", due: "2026-10-10T18:15")], lead: 3)
        guard case .create(let content) = actions.first else {
            Issue.record("expected a create, got \(actions)")
            return
        }
        #expect(content.alert == Self.before(days: 3))
    }

    @Test func timedDueCarriesItsTimeZoneAndAllDayDoesNot() {
        let actions = Self.plan([Self.task("timed", due: "2026-10-10T10:00"), Self.task("allday", due: "2026-10-10")])
        let contents = actions.compactMap { action -> ReminderSync.Content? in
            if case .create(let content) = action { return content }
            return nil
        }
        #expect(contents.map(\.dueTimeZoneID) == ["America/Los_Angeles", nil])
    }

    @Test func timedReminderWithoutTimeZoneIsRewritten() {
        // Written before due times carried their zone: the phone shows
        // "(… GMT)" until it's rewritten.
        let item = Self.task("t1", due: "2026-10-10T10:00")
        let reminder = Self.existing(item) { $0.dueTimeZoneID = nil }
        #expect(Self.plan([item], [reminder]) == [.update(reminderID: "R1", Self.existing(item).content)])
    }

    @Test func alertIsFixedSecondsEvenAcrossDSTChange() {
        // DST ends 2026-11-01 in Los Angeles. EventKit's relative alerts are
        // in seconds, so a 1-day alert spanning the change lands an hour off
        // (10:00 → 11:00 local the day before) — the accepted trade-off for
        // alerts the iPhone shows without "(… GMT)".
        let actions = Self.plan([Self.task("t1", due: "2026-11-01T10:00")])
        guard case .create(let content) = actions.first else {
            Issue.record("expected a create, got \(actions)")
            return
        }
        #expect(content.alert == Self.before(days: 1))
    }

    @Test func pastAlertIsLeftOffAndNoDueMeansNoAlert() {
        let actions = Self.plan([Self.task("overdue", due: "2026-09-15"), Self.task("undated", due: nil)])
        let contents = actions.compactMap { action -> ReminderSync.Content? in
            if case .create(let content) = action { return content }
            return nil
        }
        #expect(contents.count == 2)
        #expect(contents.allSatisfy { $0.alert == nil })
        #expect(contents[0].due == ReminderSync.Due(year: 2026, month: 9, day: 15))
        #expect(contents[1].due == nil)
    }

    @Test func repeatingTaskShowsItsRepeatInTitleAndNotes() {
        let actions = Self.plan([
            Self.task("monthly", notes: "Front and back", repeats: "monthly-nth-last-3"),
            Self.task("quarterly", repeats: "3-months"),
            Self.task("once"),
        ])
        let contents = actions.compactMap { action -> ReminderSync.Content? in
            if case .create(let content) = action { return content }
            return nil
        }
        #expect(contents.map(\.title) == ["↻ Task monthly", "↻ Task quarterly", "Task once"])
        #expect(contents.map(\.notes) == [
            "Front and back\n\nRepeats: Last Wednesday of each month",
            "Repeats: Every 3 months",
            nil,
        ])
    }

    @Test func repeatingRecordShowsItsRepeatToo() {
        let actions = Self.plan([Self.record("r1", repeats: "1-years")])
        guard case .create(let content) = actions.first else {
            Issue.record("expected a create, got \(actions)")
            return
        }
        #expect(content.title == "↻ Record r1")
        #expect(content.notes == "Filter\n\nRepeats: Annually")
    }

    @Test func doneTaskWithoutReminderGetsNone() {
        #expect(Self.plan([Self.task("t1", done: true)]).isEmpty)
    }

    @Test func dueRecordGetsReminder() {
        let actions = Self.plan([Self.record("r1")])
        guard case .create(let content) = actions.first else {
            Issue.record("expected a create, got \(actions)")
            return
        }
        #expect(content.url == URL(string: "homelog://record/r1?done=0"))
        #expect(content.notes == "Filter")
        #expect(content.alert == Self.before(days: 1, plusHours: 9))
    }

    // MARK: - Keeping in step

    @Test func unchangedReminderNeedsNothing() {
        let item = Self.task("t1")
        #expect(Self.plan([item], [Self.existing(item)]).isEmpty)
    }

    @Test func homeLogEditsOverwriteReminder() {
        let item = Self.task("t1")
        let reminder = Self.existing(item) { $0.title = "Renamed in Reminders" }
        let actions = Self.plan([item], [reminder])
        #expect(actions == [.update(reminderID: "R1", Self.existing(item).content)])
    }

    @Test func passedAlertDoesNotCauseRewrite() {
        // Created when its alert was still ahead; that time has now passed.
        let item = Self.task("t1", due: "2026-10-01T18:00")
        let reminder = Self.existing(item) { $0.alert = .other }
        #expect(Self.plan([item], [reminder]).isEmpty)
    }

    @Test func absoluteAlertIsReplacedWithRelativeOne() {
        // HomeLog wrote absolute alerts before 2026-10-01; the phone showed
        // them with "(… GMT)".
        let item = Self.task("t1")
        let reminder = Self.existing(item) { $0.alert = .other }
        #expect(Self.plan([item], [reminder]) == [.update(reminderID: "R1", Self.existing(item).content)])
    }

    @Test func leadTimeChangeMovesAlert() {
        let item = Self.task("t1")
        let actions = Self.plan([item], [Self.existing(item)], lead: 2)
        guard case .update(_, let content) = actions.first else {
            Issue.record("expected an update, got \(actions)")
            return
        }
        #expect(content.alert == Self.before(days: 2, plusHours: 9))
    }

    // MARK: - Task completion, both ways

    @Test func checkedOffInRemindersCompletesTask() {
        let item = Self.task("t1")
        let reminder = Self.existing(item, completedInReminders: true)
        let actions = Self.plan([item], [reminder])
        #expect(actions.first == .setTaskDone(taskID: "t1", done: true))
        // The link now records "done", so the next sync sees no change.
        guard case .update(_, let content) = actions.last else {
            Issue.record("expected an update, got \(actions)")
            return
        }
        #expect(content.isCompleted)
        #expect(content.url == URL(string: "homelog://task/t1?done=1"))
        #expect(content.alert == nil)
    }

    @Test func uncheckedInRemindersUncompletesTask() {
        let item = Self.task("t1", done: true)
        let reminder = Self.existing(item, completedInReminders: false)
        #expect(Self.plan([item], [reminder]).first == .setTaskDone(taskID: "t1", done: false))
    }

    @Test func completedInHomeLogCompletesReminder() {
        // HomeLog last wrote "not done"; the reminder hasn't changed.
        let item = Self.task("t1", done: true)
        let reminder = Self.existing(item, done: false)
        let actions = Self.plan([item], [reminder])
        #expect(actions == [.update(reminderID: "R1", Self.existing(item).content)])
    }

    @Test func turningSyncBackOnDoesNotUndoHomeLogWork() {
        // Completed in HomeLog while sync was off: the reminder still says
        // "not done" — which is what HomeLog last wrote — so HomeLog wins.
        let item = Self.task("t1", done: true)
        let reminder = Self.existing(item, done: false)
        #expect(!Self.plan([item], [reminder]).contains(.setTaskDone(taskID: "t1", done: false)))
    }

    @Test func bothSidesAgreeAfterReminderChangeNeedsNoTaskAction() {
        // Checked off in both places: only the link needs catching up.
        let item = Self.task("t1", done: true)
        let reminder = Self.existing(item, done: false, completedInReminders: true)
        let actions = Self.plan([item], [reminder])
        #expect(actions == [.update(reminderID: "R1", Self.existing(item).content)])
    }

    // MARK: - Records, deletes, strays

    @Test func checkedOffRecordReminderIsLeftAlone() {
        let item = Self.record("r1")
        let reminder = Self.existing(item, completedInReminders: true) { $0.title = "Done it" }
        #expect(Self.plan([item], [reminder]).isEmpty)
    }

    @Test func supersededRecordAndDeletedTaskLoseTheirReminders() {
        let reminders = [
            Self.existing(Self.record("old"), id: "R1"),
            Self.existing(Self.task("gone"), id: "R2"),
        ]
        let actions = Self.plan([Self.record("new")], reminders)
        #expect(actions.contains(.delete(reminderID: "R1")))
        #expect(actions.contains(.delete(reminderID: "R2")))
        #expect(actions.filter { if case .create = $0 { return true } else { return false } }.count == 1)
    }

    @Test func reminderDeletedInRemindersIsRecreated() {
        // No reminder links to t1 any more.
        #expect(Self.plan([Self.task("t1")]).count == 1)
    }

    @Test func remindersWithoutHomeLogLinkAreIgnored() {
        let mine = ReminderSync.Existing(reminderID: "R9", content: ReminderSync.Content(
            title: "Buy milk", notes: nil, due: nil, alert: nil, isCompleted: false, url: nil
        ))
        #expect(Self.plan([], [mine]).isEmpty)
    }

    @Test func duplicateLinksKeepTheFirst() {
        let item = Self.task("t1")
        let actions = Self.plan([item], [Self.existing(item, id: "R1"), Self.existing(item, id: "R2")])
        #expect(actions == [.delete(reminderID: "R2")])
    }

    @Test func emptyNotesMatchMissingNotes() {
        let item = Self.task("t1")
        let reminder = Self.existing(item) { $0.notes = "" }
        #expect(Self.plan([item], [reminder]).isEmpty)
    }
}
