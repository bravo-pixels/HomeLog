import Foundation
import GRDB

/// Owns the single GRDB connection to the HomeLog database.
///
/// Deliberately a `DatabaseQueue` (one serialized connection) rather than a
/// `DatabasePool`: this app is designed so exactly one device is ever the
/// active reader/writer at a time (see `SharedStore`), so there's no benefit
/// to WAL mode's concurrent-reader support — and WAL's split `-wal`/`-shm`
/// sidecar files are a real liability once the database file lives in a
/// folder synced by iCloud Drive or Dropbox. A sync that captures the main
/// file but not yet its sidecars (or vice versa) can hand another device a
/// torn, inconsistent view. Plain rollback-journal mode keeps the database a
/// single consistent file whenever no transaction is in flight, which is the
/// only moment a cloud sync engine can safely grab it anyway.
public final class AppDatabase {
    public let dbQueue: DatabaseQueue

    /// Opens the database and, when `migrate` is true, applies any pending
    /// migrations. `DatabaseSession` passes false so it can check
    /// `hasPendingMigrations()` first and refuse to migrate without a
    /// snapshot.
    public init(path: String, migrate: Bool = true) throws {
        var configuration = Configuration()
        configuration.prepareDatabase { db in
            try db.execute(sql: "PRAGMA journal_mode = DELETE")
            try db.execute(sql: "PRAGMA foreign_keys = ON")
        }
        dbQueue = try DatabaseQueue(path: path, configuration: configuration)
        if migrate {
            try self.migrate()
        }
    }

    public func hasPendingMigrations() throws -> Bool {
        try dbQueue.read { db in try !Migrations.migrator().hasCompletedMigrations(db) }
    }

    public func migrate() throws {
        try Migrations.migrator().migrate(dbQueue)
    }

    /// For tests and SwiftUI previews: a fully migrated in-memory database.
    public static func inMemory() throws -> AppDatabase {
        try AppDatabase(path: ":memory:")
    }
}
