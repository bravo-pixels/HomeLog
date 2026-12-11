import Testing
import Foundation
@testable import HomeLogCore

@Suite final class DatabaseSessionTests {
    private let sharedFolder: URL
    private let snapshotsDir: URL

    init() throws {
        let base = testTemporaryDirectory().appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let resolvedBase = base.resolvingSymlinksInPath()
        sharedFolder = resolvedBase.appendingPathComponent("SharedFolder", isDirectory: true)
        try FileManager.default.createDirectory(at: sharedFolder, withIntermediateDirectories: true)
        snapshotsDir = resolvedBase.appendingPathComponent("Snapshots", isDirectory: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: sharedFolder.deletingLastPathComponent())
    }

    @Test func opensAndMigratesFreshDatabase() throws {
        let session = try DatabaseSession.open(folderURL: sharedFolder, deviceName: "MacBook Pro", snapshotsDirectory: snapshotsDir)
        #expect(session.warnings.conflictingLock == nil)
        #expect(session.warnings.conflictedCopies.isEmpty)

        let count = try session.database.dbQueue.read { db in try Home.fetchCount(db) }
        #expect(count == 0)
    }

    @Test func secondDeviceSeesConflictingLockWhileFirstIsOpen() throws {
        let first = try DatabaseSession.open(folderURL: sharedFolder, deviceName: "Mac Studio", snapshotsDirectory: snapshotsDir)

        let second = try DatabaseSession.open(folderURL: sharedFolder, deviceName: "MacBook Pro", snapshotsDirectory: snapshotsDir)
        #expect(second.warnings.conflictingLock?.deviceName == "Mac Studio")

        first.close()
    }

    @Test func closeReleasesLockForNextOpen() throws {
        let first = try DatabaseSession.open(folderURL: sharedFolder, deviceName: "Mac Studio", snapshotsDirectory: snapshotsDir)
        first.close()

        let second = try DatabaseSession.open(folderURL: sharedFolder, deviceName: "MacBook Pro", snapshotsDirectory: snapshotsDir)
        #expect(second.warnings.conflictingLock == nil)
    }

    @Test func snapshotTakenWhenReopeningAnExistingDatabase() throws {
        let first = try DatabaseSession.open(folderURL: sharedFolder, deviceName: "Mac Studio", snapshotsDirectory: snapshotsDir)
        try first.database.dbQueue.write { db in try Home(name: "Main House").insert(db) }
        first.close()

        // No file existed yet on the *first* open, so no snapshot was taken then;
        // this second open finds an existing file and should snapshot it.
        _ = try DatabaseSession.open(folderURL: sharedFolder, deviceName: "Mac Studio", snapshotsDirectory: snapshotsDir)

        let snapshots = try FileManager.default.contentsOfDirectory(at: snapshotsDir, includingPropertiesForKeys: nil)
        #expect(snapshots.count == 1)
    }

    /// Makes every snapshot fail: a plain file where the snapshots folder
    /// should be, so creating the folder throws.
    private func blockSnapshots() throws {
        try Data("not a folder".utf8).write(to: snapshotsDir)
    }

    private var databasePath: String {
        sharedFolder.appendingPathComponent(DatabaseSession.databaseFileName).path
    }

    @Test func pendingMigrationWithoutSnapshotRefusesToOpen() throws {
        do {
            let old = try AppDatabase(path: databasePath, migrate: false)
            try Migrations.migrator().migrate(old.dbQueue, upTo: "v2_add_system_icon")
            try old.dbQueue.write { db in try Home(name: "Main House").insert(db) }
        }
        try blockSnapshots()

        #expect(throws: DatabaseSessionError.self) {
            _ = try DatabaseSession.open(folderURL: sharedFolder, deviceName: "Mac Studio", snapshotsDirectory: snapshotsDir)
        }

        // Left exactly as it was: still at v2, data intact, no lock taken.
        let reopened = try AppDatabase(path: databasePath, migrate: false)
        let (completed, homes) = try reopened.dbQueue.read { db in
            (try Migrations.migrator().completedMigrations(db), try Home.fetchCount(db))
        }
        #expect(completed == ["v1_initial_schema", "v2_add_system_icon"])
        #expect(homes == 1)
        let lock = sharedFolder.appendingPathComponent(".homelog.lock")
        #expect(!FileManager.default.fileExists(atPath: lock.path))
    }

    @Test func snapshotFailureIsNonFatalWhenNothingToMigrate() throws {
        let first = try DatabaseSession.open(folderURL: sharedFolder, deviceName: "Mac Studio", snapshotsDirectory: snapshotsDir)
        try first.database.dbQueue.write { db in try Home(name: "Main House").insert(db) }
        first.close()
        try blockSnapshots()

        let second = try DatabaseSession.open(folderURL: sharedFolder, deviceName: "Mac Studio", snapshotsDirectory: snapshotsDir)
        let count = try second.database.dbQueue.read { db in try Home.fetchCount(db) }
        #expect(count == 1)
    }
}
