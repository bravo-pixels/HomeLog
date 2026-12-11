import Testing
import Foundation
import GRDB
@testable import HomeLogCore

@Suite struct TaskCompletionTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private var losAngeles: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }

    /// An in-memory database with one home + system, and `task` inserted.
    private func database(with task: MaintenanceTask) throws -> AppDatabase {
        let db = try AppDatabase.inMemory()
        try db.dbQueue.write { database in
            try Home(id: "h1", name: "Home").insert(database)
            try System(id: "s1", name: "HVAC", homeId: "h1").insert(database)
            try task.insert(database)
        }
        return db
    }

    private func recurring(
        dueDate: String = "2026-03-01", interval: String = "1-months", repeatEnd: String? = nil
    ) -> MaintenanceTask {
        MaintenanceTask(
            id: "t1", title: "Replace filter", description: "Use MERV 11",
            dueDate: dueDate, repeatInterval: interval, repeatEnd: repeatEnd,
            cost: 25, systemId: "s1",
            createdAt: "2026-01-01 00:00:00", updatedAt: "2026-01-01 00:00:00"
        )
    }

    private func allTasks(_ db: AppDatabase) throws -> [MaintenanceTask] {
        try db.dbQueue.read { try MaintenanceTask.fetchAll($0, sql: "SELECT * FROM tasks ORDER BY due_date") }
    }

    // MARK: - complete

    @Test func completingRecurringTaskCreatesNextOccurrence() throws {
        let db = try database(with: recurring())
        let next = try db.dbQueue.write {
            try TaskCompletion.complete(taskID: "t1", in: $0, now: "2026-03-02 10:00:00", calendar: utc)
        }

        let tasks = try allTasks(db)
        #expect(tasks.count == 2)
        #expect(tasks[0].id == "t1")
        #expect(tasks[0].status == "done")
        #expect(tasks[1].id == next?.id)
        #expect(tasks[1].status == "upcoming")
        #expect(tasks[1].dueDate == "2026-04-01")
        #expect(tasks[1].title == "Replace filter")
        #expect(tasks[1].description == "Use MERV 11")
        #expect(tasks[1].cost == 25)
        #expect(tasks[1].repeatInterval == "1-months")
    }

    @Test func completingNonRecurringTaskOnlyMarksDone() throws {
        var task = recurring()
        task.repeatInterval = nil
        let db = try database(with: task)
        try db.dbQueue.write { _ = try TaskCompletion.complete(taskID: "t1", in: $0, calendar: utc) }

        let tasks = try allTasks(db)
        #expect(tasks.count == 1)
        #expect(tasks[0].status == "done")
    }

    @Test func recurringTaskWithoutDueDateDoesNotRollForward() throws {
        var task = recurring()
        task.dueDate = nil
        let db = try database(with: task)
        try db.dbQueue.write { _ = try TaskCompletion.complete(taskID: "t1", in: $0, calendar: utc) }
        #expect(try allTasks(db).count == 1)
    }

    @Test func completingTwiceCreatesOnlyOneOccurrence() throws {
        let db = try database(with: recurring())
        try db.dbQueue.write { database in
            _ = try TaskCompletion.complete(taskID: "t1", in: database, calendar: utc)
            _ = try TaskCompletion.complete(taskID: "t1", in: database, calendar: utc)
        }
        #expect(try allTasks(db).count == 2)
    }

    @Test func countEndDecrementsAndStopsAtLastOccurrence() throws {
        let db = try database(with: recurring(repeatEnd: "count-2"))
        let next = try db.dbQueue.write { try TaskCompletion.complete(taskID: "t1", in: $0, calendar: utc) }
        #expect(next?.repeatEnd == "count-1")

        let last = try db.dbQueue.write { try TaskCompletion.complete(taskID: next!.id, in: $0, calendar: utc) }
        #expect(last == nil)
        #expect(try allTasks(db).count == 2)
    }

    @Test func untilEndStopsPastEndDate() throws {
        let db = try database(with: recurring(repeatEnd: "until-2026-03-15"))
        let next = try db.dbQueue.write { try TaskCompletion.complete(taskID: "t1", in: $0, calendar: utc) }
        #expect(next == nil)
    }

    @Test func dateTimeDueDateKeepsTimeComponent() {
        let next = TaskCompletion.nextOccurrence(of: recurring(dueDate: "2026-03-01T09:30"), calendar: utc)
        #expect(next?.dueDate == "2026-04-01T09:30")
    }

    /// DST starts in the US on 2026-03-08; weekly roll-forward across it
    /// must land on the same local date and time, not an hour or a day off.
    @Test func rollForwardAcrossDSTKeepsLocalDateAndTime() {
        let dateOnly = TaskCompletion.nextOccurrence(of: recurring(dueDate: "2026-03-05", interval: "1-weeks"), calendar: losAngeles)
        #expect(dateOnly?.dueDate == "2026-03-12")

        let withTime = TaskCompletion.nextOccurrence(of: recurring(dueDate: "2026-03-05T08:00", interval: "1-weeks"), calendar: losAngeles)
        #expect(withTime?.dueDate == "2026-03-12T08:00")
    }

    // MARK: - uncomplete

    @Test func uncompletingRemovesUntouchedOccurrence() throws {
        let db = try database(with: recurring())
        try db.dbQueue.write { database in
            _ = try TaskCompletion.complete(taskID: "t1", in: database, now: "2026-03-02 10:00:00", calendar: utc)
            let removed = try TaskCompletion.uncomplete(taskID: "t1", in: database, now: "2026-03-02 10:00:05", calendar: utc)
            #expect(removed != nil)
        }

        let tasks = try allTasks(db)
        #expect(tasks.count == 1)
        #expect(tasks[0].status == "upcoming")
        #expect(tasks[0].dueDate == "2026-03-01")
    }

    @Test func completeUncompleteCompleteLeavesOneOccurrence() throws {
        let db = try database(with: recurring())
        try db.dbQueue.write { database in
            _ = try TaskCompletion.complete(taskID: "t1", in: database, now: "2026-03-02 10:00:00", calendar: utc)
            _ = try TaskCompletion.uncomplete(taskID: "t1", in: database, now: "2026-03-02 10:00:05", calendar: utc)
            _ = try TaskCompletion.complete(taskID: "t1", in: database, now: "2026-03-02 10:00:09", calendar: utc)
        }
        #expect(try allTasks(db).count == 2)
    }

    @Test func uncompletingKeepsEditedOccurrence() throws {
        let db = try database(with: recurring())
        try db.dbQueue.write { database in
            var next = try TaskCompletion.complete(taskID: "t1", in: database, now: "2026-03-02 10:00:00", calendar: utc)!
            next.description = "Use MERV 13"
            next.updatedAt = "2026-03-03 09:00:00"
            try next.update(database)

            let removed = try TaskCompletion.uncomplete(taskID: "t1", in: database, now: "2026-03-04 10:00:00", calendar: utc)
            #expect(removed == nil)
        }

        let tasks = try allTasks(db)
        #expect(tasks.count == 2)
        #expect(tasks.allSatisfy { $0.status == "upcoming" })
    }

    @Test func uncompletingKeepsOccurrenceWithAttachment() throws {
        let db = try database(with: recurring())
        try db.dbQueue.write { database in
            let next = try TaskCompletion.complete(taskID: "t1", in: database, now: "2026-03-02 10:00:00", calendar: utc)!
            try database.execute(sql: """
                INSERT INTO receipts (id, filename, original_name, mime_type, size)
                VALUES ('r1', 'f.pdf', 'f.pdf', 'application/pdf', 1)
                """)
            try database.execute(
                sql: "INSERT INTO attachments (id, receipt_id, task_id) VALUES ('a1', 'r1', ?)",
                arguments: [next.id]
            )

            let removed = try TaskCompletion.uncomplete(taskID: "t1", in: database, calendar: utc)
            #expect(removed == nil)
        }
        #expect(try allTasks(db).count == 2)
    }

    @Test func uncompletingNonRecurringTaskOnlyRevertsStatus() throws {
        var task = recurring()
        task.repeatInterval = nil
        let db = try database(with: task)
        try db.dbQueue.write { database in
            _ = try TaskCompletion.complete(taskID: "t1", in: database, calendar: utc)
            _ = try TaskCompletion.uncomplete(taskID: "t1", in: database, calendar: utc)
        }

        let tasks = try allTasks(db)
        #expect(tasks.count == 1)
        #expect(tasks[0].status == "upcoming")
    }
}
