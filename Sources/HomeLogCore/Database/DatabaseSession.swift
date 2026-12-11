import Foundation

/// Non-fatal conditions surfaced while opening a `DatabaseSession`, worth
/// showing the user but not worth blocking on — see `SharedStore`'s doc
/// comment for why neither of these can be enforced, only reported.
public struct DatabaseSessionWarnings {
    public let conflictingLock: DeviceLock?
    public let conflictedCopies: [URL]
}

public enum DatabaseSessionError: LocalizedError {
    /// Migrations were pending but the pre-open snapshot failed, so the
    /// database was left unmigrated rather than changed without a backup.
    case snapshotFailedBeforeMigration(underlying: any Error)

    public var errorDescription: String? {
        switch self {
        case .snapshotFailedBeforeMigration(let underlying):
            return "HomeLog needs to update this database but couldn't back it up first, so nothing was changed. (\(underlying.localizedDescription))"
        }
    }
}

/// Ties together opening the database file and the shared-folder safety net
/// (`SharedStore`) into one entry point: check for a conflicting lock, note
/// any conflicted-copy files, snapshot the existing file before touching it,
/// open it, migrate it (only if the snapshot succeeded or nothing is
/// pending), then acquire this device's lock.
///
/// Platform-specific concerns (picking `folderURL` via a folder picker,
/// persisting access to it via a security-scoped bookmark) belong in the app
/// target, not here — this type only needs a URL it can already read/write.
public final class DatabaseSession {
    public static let databaseFileName = "homelog.sqlite"

    public let database: AppDatabase
    public let sharedStore: SharedStore
    public let warnings: DatabaseSessionWarnings

    private var lockReleased = false

    public static func open(
        folderURL: URL,
        deviceName: String,
        snapshotsDirectory: URL = SharedStore.defaultSnapshotsDirectory()
    ) throws -> DatabaseSession {
        let databaseURL = folderURL.appendingPathComponent(databaseFileName)
        let sharedStore = SharedStore(databaseURL: databaseURL, snapshotsDirectory: snapshotsDirectory)

        let warnings = DatabaseSessionWarnings(
            conflictingLock: sharedStore.conflictingLock(currentDevice: deviceName),
            conflictedCopies: (try? sharedStore.detectConflictedCopies()) ?? []
        )

        // Taken before the connection opens. A missing file (first run) is
        // not a failure — there's nothing to back up.
        var snapshotError: (any Error)?
        do {
            _ = try sharedStore.snapshotBeforeWrite()
        } catch {
            snapshotError = error
        }

        // A failed snapshot is non-fatal for day-to-day opens, but a
        // migration rewrites tables, so never run one without a backup.
        let database = try AppDatabase(path: databaseURL.path, migrate: false)
        if let snapshotError, try database.hasPendingMigrations() {
            throw DatabaseSessionError.snapshotFailedBeforeMigration(underlying: snapshotError)
        }
        try database.migrate()
        try sharedStore.acquireLock(deviceName: deviceName)

        return DatabaseSession(database: database, sharedStore: sharedStore, warnings: warnings)
    }

    private init(database: AppDatabase, sharedStore: SharedStore, warnings: DatabaseSessionWarnings) {
        self.database = database
        self.sharedStore = sharedStore
        self.warnings = warnings
    }

    /// Releases this device's advisory lock. Call when quitting or switching
    /// to a different database folder. Safe to call more than once.
    public func close() {
        guard !lockReleased else { return }
        lockReleased = true
        try? sharedStore.releaseLock()
    }

    deinit {
        close()
    }
}
