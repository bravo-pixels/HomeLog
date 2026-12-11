import Testing
import GRDB
@testable import HomeLogCore

/// `ReceiptCleanup.performDelete` on the step 4 seed data:
/// - rc1 `a.pdf`: record r2's file, also attached to item i1 (system s1);
/// - rc2 `b.jpg`: task t1's file (system s1);
/// - rc3 `c.pdf`: record r4's file (system s2);
/// plus rc9 `z.pdf`, added here, already orphaned (no links, no record).
@Suite struct ReceiptCleanupTests {
    private static func database() throws -> AppDatabase {
        let database = try DeleteRulesTests.seededDatabase()
        try database.dbQueue.write { db in
            try db.execute(sql: """
                INSERT INTO receipts (id, filename, original_name, mime_type, size, service_record_id)
                VALUES ('rc9', 'z.pdf', 'old.pdf', 'application/pdf', 10, NULL)
                """)
        }
        return database
    }

    private static func receiptIDs(_ db: Database) throws -> [String] {
        try String.fetchAll(db, sql: "SELECT id FROM receipts ORDER BY id")
    }

    @Test func systemDeleteReturnsEveryFileUnderIt() throws {
        let database = try Self.database()
        let filenames = try database.dbQueue.write { db in
            try ReceiptCleanup.performDelete(db) { _ = try System.deleteOne(db, key: "s1") }
        }

        #expect(filenames == [
            ReceiptCleanup.FreedFile(storedName: "a.pdf", originalName: "repair.pdf"),
            ReceiptCleanup.FreedFile(storedName: "b.jpg", originalName: "filter.jpg"),
        ])
        // rc1 cascaded with its record; rc2 lost its only link. rc3 (other
        // system) and rc9 (older orphan) stay.
        #expect(try database.dbQueue.read(Self.receiptIDs) == ["rc3", "rc9"])
    }

    @Test func itemDeleteReturnsFilesOfItsRecords() throws {
        let database = try Self.database()
        let filenames = try database.dbQueue.write { db in
            try ReceiptCleanup.performDelete(db) { _ = try Item.deleteOne(db, key: "i1") }
        }

        // Record r2 belongs to i1, so it cascades with the item, and rc1
        // (r2's file, also on i1) with it.
        #expect(filenames.map(\.storedName) == ["a.pdf"])
        #expect(try database.dbQueue.read(Self.receiptIDs) == ["rc2", "rc3", "rc9"])
    }

    @Test func receiptStillLinkedElsewhereIsKept() throws {
        let database = try Self.database()
        try database.dbQueue.write { db in
            // rc2 (task t1's file) also attached to item i2, in the other system.
            try db.execute(sql: "INSERT INTO attachments (id, receipt_id, item_id) VALUES ('a9', 'rc2', 'i2')")
        }
        let filenames = try database.dbQueue.write { db in
            try ReceiptCleanup.performDelete(db) { _ = try MaintenanceTask.deleteOne(db, key: "t1") }
        }

        #expect(filenames.isEmpty)
        #expect(try database.dbQueue.read(Self.receiptIDs) == ["rc1", "rc2", "rc3", "rc9"])
        let rc2Links = try database.dbQueue.read { db in
            try String.fetchAll(db, sql: "SELECT id FROM attachments WHERE receipt_id = 'rc2'")
        }
        #expect(rc2Links == ["a9"])
    }

    @Test func recordDeleteReturnsItsFile() throws {
        let database = try Self.database()
        let filenames = try database.dbQueue.write { db in
            try ReceiptCleanup.performDelete(db) { _ = try ServiceRecord.deleteOne(db, key: "r4") }
        }

        #expect(filenames.map(\.storedName) == ["c.pdf"])
        #expect(try database.dbQueue.read(Self.receiptIDs) == ["rc1", "rc2", "rc9"])
    }

    @Test func olderOrphanIsLeftAlone() throws {
        let database = try Self.database()
        let filenames = try database.dbQueue.write { db in
            try ReceiptCleanup.performDelete(db) { _ = try MaintenanceTask.deleteOne(db, key: "t3") }
        }

        // t3 has no attachments; rc9 was orphaned before this delete.
        #expect(filenames.isEmpty)
        #expect(try database.dbQueue.read(Self.receiptIDs) == ["rc1", "rc2", "rc3", "rc9"])
    }

    @Test func failedDeleteRollsBackEverything() throws {
        struct Abort: Error {}
        let database = try Self.database()
        let before = try database.dbQueue.read(DeleteRulesTests.allRows)

        #expect(throws: Abort.self) {
            try database.dbQueue.write { db in
                _ = try ReceiptCleanup.performDelete(db) {
                    _ = try System.deleteOne(db, key: "s1")
                    throw Abort()
                }
            }
        }

        #expect(try database.dbQueue.read(DeleteRulesTests.allRows) == before)
    }
}
