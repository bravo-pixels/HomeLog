import Foundation
import Testing
import GRDB
@testable import HomeLogCore

/// v4_retire_caldav: the reference's CalDAV/SMTP settings (with their
/// plain-text passwords) are gone — from the table and from the file — the
/// lead time survives under its new key, and `tasks.caldav_sequence` is
/// dropped without touching anything else.
@Suite struct RetireCaldavMigrationTests {
    private static let secret = "s3cret-\(UUID().uuidString)"

    /// A file database at v3 with the step 4 seed data and the reference's
    /// settings, as the import left them.
    private static func databaseAtV3(leadDays: String? = "2") throws -> (AppDatabase, URL) {
        let folder = testTemporaryDirectory().appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("homelog.sqlite")
        let database = try AppDatabase(path: url.path, migrate: false)
        try Migrations.migrator().migrate(database.dbQueue, upTo: "v2_add_system_icon")
        try database.dbQueue.write(DeleteRulesTests.seed)
        try Migrations.migrator().migrate(database.dbQueue, upTo: "v3_delete_rules")
        try database.dbQueue.write { db in
            var settings: [String: String] = [
                "caldav_url": "https://dav.example.com/u/tasks", "caldav_username": "me",
                "caldav_password": secret, "caldav_timezone": "America/Los_Angeles",
                "smtp_host": "smtp.example.com", "smtp_port": "587", "smtp_user": "me@example.com",
                "smtp_pass": secret, "smtp_from": "me@example.com", "notification_email": "me@example.com",
                "notes_html_migrated": "1",
            ]
            if let leadDays { settings["caldav_reminder_days"] = leadDays }
            for (key, value) in settings {
                try db.execute(sql: "INSERT INTO settings (key, value) VALUES (?, ?)", arguments: [key, value])
            }
        }
        return (database, url)
    }

    @Test func removesCaldavAndSmtpSettingsAndKeepsLeadTime() throws {
        let (database, _) = try Self.databaseAtV3()
        try database.migrate()

        let settings = try database.dbQueue.read { db in
            try Dictionary(uniqueKeysWithValues: Row.fetchAll(db, sql: "SELECT key, value FROM settings")
                .map { ($0["key"] as String, $0["value"] as String) })
        }
        // theme comes from the seed; notes_html_migrated is unrelated.
        #expect(settings == ["theme": "dark", "notes_html_migrated": "1", "reminder_lead_days": "2"])
    }

    @Test func noLeadTimeMeansNoNewSetting() throws {
        let (database, _) = try Self.databaseAtV3(leadDays: nil)
        try database.migrate()

        let keys = try database.dbQueue.read { db in
            try String.fetchAll(db, sql: "SELECT key FROM settings ORDER BY key")
        }
        #expect(keys == ["notes_html_migrated", "theme"])
    }

    @Test func passwordsAreGoneFromTheFile() throws {
        let (database, url) = try Self.databaseAtV3()
        #expect(try Data(contentsOf: url).range(of: Data(Self.secret.utf8)) != nil)

        try database.migrate()

        #expect(try Data(contentsOf: url).range(of: Data(Self.secret.utf8)) == nil)
    }

    @Test func dropsCaldavSequenceAndKeepsTasks() throws {
        let (database, _) = try Self.databaseAtV3()
        let before = try database.dbQueue.read { db in
            try Row.fetchAll(db, sql: "SELECT id, title, due_date, status, reminder_sent FROM tasks ORDER BY id")
        }

        try database.migrate()

        try database.dbQueue.read { db in
            let columns = try db.columns(in: "tasks").map(\.name)
            #expect(!columns.contains("caldav_sequence"))
            #expect(columns.contains("reminder_sent"))
            let after = try Row.fetchAll(db, sql: "SELECT id, title, due_date, status, reminder_sent FROM tasks ORDER BY id")
            #expect(after == before)
            #expect(try Array(db.foreignKeyViolations()).isEmpty)
        }
        // The model decodes without the dropped column.
        let tasks = try database.dbQueue.read { db in try MaintenanceTask.fetchAll(db) }
        #expect(tasks.count == 4)
    }
}
