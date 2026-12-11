import Testing
import GRDB
@testable import HomeLogCore

@Suite struct MigrationTests {
    @Test func migratorCreatesAllTables() throws {
        let db = try AppDatabase.inMemory()
        let tables = try db.dbQueue.read { database in
            try String.fetchSet(database, sql: "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'grdb_%'")
        }
        let expected: Set<String> = [
            "homes", "systems", "items", "contractors", "services",
            "service_records", "tasks", "receipts", "attachments", "settings",
        ]
        #expect(tables == expected)
    }

    @Test func foreignKeysEnforced() throws {
        let db = try AppDatabase.inMemory()
        #expect(throws: (any Error).self) {
            try db.dbQueue.write { database in
                try database.execute(
                    sql: "INSERT INTO systems (id, name, home_id) VALUES ('s1', 'HVAC', 'missing-home')"
                )
            }
        }
    }

    @Test func cascadeDeleteFromHomeToItem() throws {
        let db = try AppDatabase.inMemory()
        let home = Home(id: "h1", name: "Main House")
        let system = System(id: "s1", name: "HVAC", homeId: "h1")
        let item = Item(id: "i1", name: "Furnace", systemId: "s1")

        try db.dbQueue.write { database in
            try home.insert(database)
            try system.insert(database)
            try item.insert(database)
        }

        try db.dbQueue.write { database in
            _ = try Home.deleteOne(database, key: "h1")
        }

        let remainingItems = try db.dbQueue.read { database in
            try Item.fetchCount(database)
        }
        #expect(remainingItems == 0)
    }
}
