import Foundation
import Testing
import GRDB
@testable import HomeLogCore

/// The Reminders sync trigger fires after commits that touch tasks, records
/// or their parents — including a system delete that cascades — and not for
/// unrelated tables.
@Suite struct SyncedTablesObservationTests {
    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        func increment() { lock.withLock { value += 1 } }
        var count: Int { lock.withLock { value } }
    }

    @Test func firesForSyncedTablesOnly() throws {
        let database = try DeleteRulesTests.seededDatabase()
        let counter = Counter()
        let observation = SyncedTablesObservation(database: database) { counter.increment() }
        defer { observation.cancel() }

        // GRDB calls onChange synchronously on the writer queue, before
        // write returns.
        try database.dbQueue.write { db in
            try db.execute(sql: "UPDATE tasks SET title = 'Renamed' WHERE id = 't1'")
        }
        #expect(counter.count == 1)

        try database.dbQueue.write { db in
            try db.execute(sql: "DELETE FROM systems WHERE id = 's2'")
        }
        #expect(counter.count == 2)

        try database.dbQueue.write { db in
            try db.execute(sql: "UPDATE contractors SET phone = '555' WHERE id = 'c1'")
            try db.execute(sql: "INSERT INTO settings (key, value) VALUES ('x', 'y')")
        }
        #expect(counter.count == 2)
    }

    @Test func cancelStopsIt() throws {
        let database = try DeleteRulesTests.seededDatabase()
        let counter = Counter()
        let observation = SyncedTablesObservation(database: database) { counter.increment() }
        observation.cancel()

        try database.dbQueue.write { db in
            try db.execute(sql: "UPDATE tasks SET title = 'Renamed' WHERE id = 't1'")
        }
        #expect(counter.count == 0)
    }
}
