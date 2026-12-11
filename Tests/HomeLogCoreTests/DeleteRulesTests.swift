import Testing
import GRDB
@testable import HomeLogCore

/// v3_delete_rules: the table rebuild keeps every row, and the new ON DELETE
/// rules make contractor and system deletes succeed with the approved
/// behavior (contractor → SET NULL, system → CASCADE incl. system-level
/// records).
@Suite struct DeleteRulesTests {
    private static let rebuiltTables = ["services", "service_records", "tasks"]
    private static let allTables = [
        "homes", "systems", "items", "contractors", "services",
        "service_records", "tasks", "receipts", "attachments", "settings",
    ]

    /// Two systems' worth of data, touching every foreign key the migration
    /// rebuilds: contractor links on all three tables, a system-only record,
    /// item/service records, receipts, and attachment links of every kind.
    static func seed(_ db: Database) throws {
        try db.execute(sql: """
            INSERT INTO homes (id, name) VALUES ('h1', 'Main House');
            INSERT INTO systems (id, name, home_id, icon) VALUES ('s1', 'HVAC', 'h1', 'fan'), ('s2', 'Plumbing', 'h1', NULL);
            INSERT INTO items (id, name, system_id, cost) VALUES ('i1', 'Furnace', 's1', 1200.5), ('i2', 'Water Heater', 's2', NULL);
            INSERT INTO contractors (id, name, company) VALUES ('c1', 'Ann', 'Air Co'), ('c2', NULL, 'Pipe Co');
            INSERT INTO services (id, name, contractor_id, system_id) VALUES ('sv1', 'Tune-up', 'c1', 's1'), ('sv2', 'Flush', NULL, 's2');
            INSERT INTO service_records (id, title, date_performed, cost, contractor_id, item_id, system_id, service_id, next_due_date, record_type) VALUES
              ('r1', 'Whole-house filter', '2026-01-02', 40, 'c1', NULL, 's1', NULL, '2026-07-02', 'service'),
              ('r2', 'Furnace repair', '2026-02-03', 300, NULL, 'i1', 's1', NULL, NULL, 'service'),
              ('r3', 'Spring tune-up', '2026-03-04', 150, NULL, NULL, 's1', 'sv1', NULL, 'service'),
              ('r4', 'Heater anode', '2026-04-05', 60, 'c2', 'i2', 's2', NULL, NULL, 'purchase');
            INSERT INTO tasks (id, title, due_date, repeat_interval, status, contractor_id, system_id, item_id, service_id, caldav_sequence) VALUES
              ('t1', 'Change filter', '2026-10-01', 'every 3 months', 'upcoming', 'c1', 's1', NULL, NULL, 2),
              ('t2', 'Inspect furnace', NULL, NULL, 'done', NULL, 's1', 'i1', NULL, 0),
              ('t3', 'Check pressure', '2026-11-01', NULL, 'upcoming', 'c1', 's2', NULL, NULL, 0),
              ('t4', 'Book tune-up', NULL, NULL, 'upcoming', NULL, 's1', NULL, 'sv1', 0);
            INSERT INTO receipts (id, filename, original_name, mime_type, size, service_record_id) VALUES
              ('rc1', 'a.pdf', 'repair.pdf', 'application/pdf', 100, 'r2'),
              ('rc2', 'b.jpg', 'filter.jpg', 'image/jpeg', 200, NULL),
              ('rc3', 'c.pdf', 'anode.pdf', 'application/pdf', 300, 'r4');
            INSERT INTO attachments (id, receipt_id, item_id, service_record_id, task_id, service_id) VALUES
              ('a1', 'rc1', NULL, 'r2', NULL, NULL),
              ('a2', 'rc1', 'i1', NULL, NULL, NULL),
              ('a3', 'rc2', NULL, NULL, 't1', NULL),
              ('a4', 'rc3', NULL, 'r4', NULL, NULL);
            INSERT INTO settings (key, value) VALUES ('theme', 'dark');
            """)
    }

    /// A database with the seed data, migrated all the way (v3 included).
    /// Also used by `ReceiptCleanupTests`.
    static func seededDatabase() throws -> AppDatabase {
        let database = try AppDatabase(path: ":memory:", migrate: false)
        try Migrations.migrator().migrate(database.dbQueue, upTo: "v2_add_system_icon")
        try database.dbQueue.write(seed)
        try database.migrate()
        return database
    }

    static func allRows(_ db: Database) throws -> [String: [Row]] {
        var result: [String: [Row]] = [:]
        for table in allTables {
            let order = table == "settings" ? "key" : "id"
            result[table] = try Row.fetchAll(db, sql: "SELECT * FROM \(table) ORDER BY \(order)")
        }
        return result
    }

    private static func count(_ db: Database, _ table: String, _ whereClause: String = "1") throws -> Int {
        try Int.fetchOne(db, sql: "SELECT count(*) FROM \(table) WHERE \(whereClause)")!
    }

    // MARK: - Migration

    @Test func migrationKeepsEveryRowUnchanged() throws {
        let database = try AppDatabase(path: ":memory:", migrate: false)
        try Migrations.migrator().migrate(database.dbQueue, upTo: "v2_add_system_icon")
        try database.dbQueue.write(Self.seed)
        let before = try database.dbQueue.read(Self.allRows)

        // Only v3: later migrations may change columns on purpose.
        try Migrations.migrator().migrate(database.dbQueue, upTo: "v3_delete_rules")

        let after = try database.dbQueue.read(Self.allRows)
        for table in Self.allTables {
            #expect(after[table]?.count == before[table]?.count, "row count changed in \(table)")
            #expect(after[table] == before[table], "row contents changed in \(table)")
        }
        #expect(before["tasks"]?.count == 4)
    }

    @Test func migrationInstallsDeleteRules() throws {
        let database = try Self.seededDatabase()
        let rules = try database.dbQueue.read { db in
            try Row.fetchAll(db, sql: """
                SELECT m.name AS tbl, f."from" AS col, f.on_delete AS rule
                FROM sqlite_schema m, pragma_foreign_key_list(m.name) f
                WHERE m.name IN ('services', 'service_records', 'tasks')
                """).map { "\($0["tbl"] as String).\($0["col"] as String)=\($0["rule"] as String)" }
        }
        let expected: Set<String> = [
            "services.contractor_id=SET NULL", "services.system_id=CASCADE",
            "service_records.contractor_id=SET NULL", "service_records.item_id=CASCADE",
            "service_records.system_id=CASCADE", "service_records.service_id=CASCADE",
            "tasks.contractor_id=SET NULL", "tasks.system_id=CASCADE",
            "tasks.item_id=CASCADE", "tasks.service_id=CASCADE",
        ]
        #expect(Set(rules) == expected)
    }

    @Test func migrationLeavesCleanSchema() throws {
        let database = try Self.seededDatabase()
        try database.dbQueue.read { db in
            try db.checkForeignKeys()
            let leftovers = try String.fetchAll(db, sql: "SELECT name FROM sqlite_schema WHERE name LIKE 'new_%'")
            #expect(leftovers.isEmpty)
            // Only SQLite's automatic primary-key indexes; no triggers/views/indexes to recreate.
            let extras = try String.fetchAll(db, sql: """
                SELECT name FROM sqlite_schema
                WHERE tbl_name IN ('services', 'service_records', 'tasks')
                  AND type != 'table' AND name NOT LIKE 'sqlite_autoindex_%'
                """)
            #expect(extras.isEmpty)
            #expect(try Migrations.migrator().hasCompletedMigrations(db))
        }
    }

    // MARK: - Contractor delete

    @Test func deletingContractorKeepsHistoryWithoutContractor() throws {
        let database = try Self.seededDatabase()
        let impact = try database.dbQueue.read { db in try ContractorDeletionImpact.fetch(db, contractorId: "c1") }
        #expect(impact == ContractorDeletionImpact(services: 1, records: 1, tasks: 2))
        #expect(impact.message == "It stays on 1 service, 1 record and 2 tasks, without a contractor.")

        let before = try database.dbQueue.read(Self.allRows)
        try database.dbQueue.write { db in _ = try Contractor.deleteOne(db, key: "c1") }

        try database.dbQueue.read { db in
            #expect(try Self.count(db, "contractors") == 1)
            #expect(try Self.count(db, "services", "contractor_id = 'c1'") == 0)
            #expect(try Self.count(db, "service_records", "contractor_id = 'c1'") == 0)
            #expect(try Self.count(db, "tasks", "contractor_id = 'c1'") == 0)
            #expect(try Self.count(db, "services", "id = 'sv1' AND contractor_id IS NULL") == 1)
            #expect(try Self.count(db, "service_records", "id = 'r1' AND contractor_id IS NULL") == 1)
            #expect(try Self.count(db, "tasks", "id IN ('t1', 't3') AND contractor_id IS NULL") == 2)
            // Nothing deleted anywhere else; c2's links untouched.
            let after = try Self.allRows(db)
            for table in Self.allTables where table != "contractors" {
                #expect(after[table]?.count == before[table]?.count, "rows lost in \(table)")
            }
            #expect(try Self.count(db, "service_records", "id = 'r4' AND contractor_id = 'c2'") == 1)
        }
    }

    @Test func unreferencedContractorHasNoExtraMessage() throws {
        let database = try Self.seededDatabase()
        try database.dbQueue.write { db in
            try db.execute(sql: "INSERT INTO contractors (id, name) VALUES ('c3', 'Nobody')")
        }
        let impact = try database.dbQueue.read { db in try ContractorDeletionImpact.fetch(db, contractorId: "c3") }
        #expect(impact.message == nil)
    }

    // MARK: - System delete

    @Test func deletingSystemRemovesEverythingUnderIt() throws {
        let database = try Self.seededDatabase()
        let impact = try database.dbQueue.read { db in try SystemDeletionImpact.fetch(db, systemId: "s1") }
        #expect(impact == SystemDeletionImpact(items: 1, services: 1, tasks: 3, records: 3, attachments: 3))
        #expect(impact.message == "This deletes 1 item, 1 service, 3 tasks, 3 records and 3 attachments. This can't be undone.")

        try database.dbQueue.write { db in _ = try System.deleteOne(db, key: "s1") }

        try database.dbQueue.read { db in
            // Everything under s1 is gone, including the system-only record r1.
            #expect(try Self.count(db, "systems", "id = 's1'") == 0)
            #expect(try Self.count(db, "items", "id = 'i1'") == 0)
            #expect(try Self.count(db, "services", "id = 'sv1'") == 0)
            #expect(try Self.count(db, "tasks", "id IN ('t1', 't2', 't4')") == 0)
            #expect(try Self.count(db, "service_records", "id IN ('r1', 'r2', 'r3')") == 0)
            #expect(try Self.count(db, "attachments", "id IN ('a1', 'a2', 'a3')") == 0)
            #expect(try Self.count(db, "receipts", "id = 'rc1'") == 0)
            // Known orphan (plan §6, later task): a task attachment's receipt row survives.
            #expect(try Self.count(db, "receipts", "id = 'rc2'") == 1)

            // The other system is untouched.
            #expect(try Self.count(db, "systems", "id = 's2'") == 1)
            #expect(try Self.count(db, "items", "id = 'i2'") == 1)
            #expect(try Self.count(db, "services", "id = 'sv2'") == 1)
            #expect(try Self.count(db, "tasks", "id = 't3'") == 1)
            #expect(try Self.count(db, "service_records", "id = 'r4'") == 1)
            #expect(try Self.count(db, "receipts", "id = 'rc3'") == 1)
            #expect(try Self.count(db, "attachments", "id = 'a4'") == 1)
            #expect(try Self.count(db, "contractors") == 2)
            try db.checkForeignKeys()
        }
    }

    @Test func emptySystemImpactSaysOnlyCantBeUndone() throws {
        let database = try Self.seededDatabase()
        try database.dbQueue.write { db in
            try db.execute(sql: "INSERT INTO systems (id, name, home_id) VALUES ('s3', 'Empty', 'h1')")
        }
        let impact = try database.dbQueue.read { db in try SystemDeletionImpact.fetch(db, systemId: "s3") }
        #expect(impact.phrases.isEmpty)
        #expect(impact.message == "This can't be undone.")
    }

    // MARK: - Failed writes

    @Test func failedWriteRollsBackCompletely() throws {
        let database = try Self.seededDatabase()
        let before = try database.dbQueue.read(Self.allRows)

        #expect(throws: DatabaseError.self) {
            try database.dbQueue.write { db in
                try db.execute(sql: "INSERT INTO homes (id, name) VALUES ('h9', 'Cabin')")
                try db.execute(sql: "INSERT INTO systems (id, name, home_id) VALUES ('s9', 'Bad', 'missing-home')")
            }
        }

        let after = try database.dbQueue.read(Self.allRows)
        #expect(after == before)
    }
}
