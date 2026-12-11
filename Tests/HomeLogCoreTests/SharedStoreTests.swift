import Testing
import Foundation
@testable import HomeLogCore

@Suite final class SharedStoreTests {
    private let tempDir: URL

    init() throws {
        let unresolved = testTemporaryDirectory().appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: unresolved, withIntermediateDirectories: true)
        // Resolved *after* creation (symlink resolution needs the path to exist)
        // so it matches the canonical paths FileManager's directory enumeration
        // APIs return (macOS's /var is a symlink to /private/var).
        tempDir = unresolved.resolvingSymlinksInPath()
    }

    deinit {
        try? FileManager.default.removeItem(at: tempDir)
    }

    private func makeStore() -> SharedStore {
        SharedStore(
            databaseURL: tempDir.appendingPathComponent("homelog.sqlite"),
            snapshotsDirectory: tempDir.appendingPathComponent("Snapshots")
        )
    }

    @Test func noConflictWhenNoLockExists() {
        let store = makeStore()
        #expect(store.conflictingLock(currentDevice: "MacBook Pro") == nil)
    }

    @Test func noConflictForOwnDevice() throws {
        let store = makeStore()
        try store.acquireLock(deviceName: "MacBook Pro")
        #expect(store.conflictingLock(currentDevice: "MacBook Pro") == nil)
    }

    @Test func conflictForDifferentRecentDevice() throws {
        let store = makeStore()
        try store.acquireLock(deviceName: "Mac Studio")
        let conflict = store.conflictingLock(currentDevice: "MacBook Pro", staleAfter: 300)
        #expect(conflict?.deviceName == "Mac Studio")
    }

    @Test func staleLockIsNotAConflict() throws {
        let store = makeStore()
        let staleLock = DeviceLock(deviceName: "Mac Studio", timestamp: Date().addingTimeInterval(-3600))
        let data = try JSONEncoder().encode(staleLock)
        try data.write(to: store.lockURL)

        #expect(store.conflictingLock(currentDevice: "MacBook Pro", staleAfter: 300) == nil)
    }

    @Test func releaseLockRemovesFile() throws {
        let store = makeStore()
        try store.acquireLock(deviceName: "MacBook Pro")
        #expect(store.currentLock() != nil)
        try store.releaseLock()
        #expect(store.currentLock() == nil)
    }

    @Test func snapshotBeforeWriteCopiesFile() throws {
        let store = makeStore()
        try "fake db contents".data(using: .utf8)!.write(to: store.databaseURL)

        let snapshot = try store.snapshotBeforeWrite()
        #expect(snapshot != nil)
        #expect(FileManager.default.fileExists(atPath: snapshot!.path))
    }

    // MARK: - Snapshot retention
    //
    // Fixed dates and a UTC calendar throughout, so results never depend on
    // the real clock or the machine's time zone (e.g. a run just after
    // midnight splitting "one day" of snapshots across two).

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func makeRetentionStore(maxSnapshots: Int = 5, calendar: Calendar? = nil) throws -> SharedStore {
        let store = SharedStore(
            databaseURL: tempDir.appendingPathComponent("homelog.sqlite"),
            snapshotsDirectory: tempDir.appendingPathComponent("Snapshots"),
            maxSnapshots: maxSnapshots,
            calendar: calendar ?? utc
        )
        try "db".data(using: .utf8)!.write(to: store.databaseURL)
        return store
    }

    /// `"2026-09-30T08:00:00Z"` → Date.
    private func at(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso)!
    }

    /// Simulates one app launch per timestamp, in order.
    private func launch(_ store: SharedStore, at timestamps: [String]) throws {
        for timestamp in timestamps {
            _ = try store.snapshotBeforeWrite(date: at(timestamp))
        }
    }

    private func snapshotName(_ iso: String) -> String {
        "homelog-\(iso.replacingOccurrences(of: ":", with: "-")).sqlite"
    }

    private func remainingFiles(_ store: SharedStore) throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: store.snapshotsDirectory.path))
    }

    @Test func snapshotPruningKeepsOnlyMaxSnapshots() throws {
        let store = try makeRetentionStore(maxSnapshots: 2)
        try launch(store, at: ["2026-09-30T10:00:00Z", "2026-09-30T10:10:00Z", "2026-09-30T10:20:00Z"])

        #expect(try remainingFiles(store) == [
            snapshotName("2026-09-30T10:10:00Z"),
            snapshotName("2026-09-30T10:20:00Z"),
        ])
    }

    @Test func multipleLaunchesInOneDayKeepFiveNewest() throws {
        let store = try makeRetentionStore()
        let launches = (1...8).map { String(format: "2026-09-30T%02d:00:00Z", $0) }
        try launch(store, at: launches)

        #expect(try remainingFiles(store) == Set(launches.suffix(5).map(snapshotName)))
    }

    @Test func gapsOfSeveralDaysKeepNewestPerDay() throws {
        let store = try makeRetentionStore()
        try launch(store, at: [
            "2026-09-01T09:00:00Z", "2026-09-01T12:00:00Z", "2026-09-01T18:00:00Z",
            "2026-09-05T10:00:00Z", "2026-09-05T20:00:00Z",
            "2026-09-12T08:00:00Z",
            "2026-09-20T07:00:00Z", "2026-09-20T09:00:00Z", "2026-09-20T11:00:00Z", "2026-09-20T13:00:00Z",
            "2026-09-30T06:00:00Z", "2026-09-30T07:00:00Z", "2026-09-30T08:00:00Z",
        ])

        #expect(try remainingFiles(store) == Set([
            // 5 most recent
            "2026-09-30T08:00:00Z", "2026-09-30T07:00:00Z", "2026-09-30T06:00:00Z",
            "2026-09-20T13:00:00Z", "2026-09-20T11:00:00Z",
            // newest from each earlier day
            "2026-09-12T08:00:00Z", "2026-09-05T20:00:00Z", "2026-09-01T18:00:00Z",
        ].map(snapshotName)))
    }

    @Test func snapshotsOlderThanThirtyDaysArePruned() throws {
        let store = try makeRetentionStore()
        try launch(store, at: [
            "2026-08-01T10:00:00Z",
            "2026-08-31T10:00:00Z", // 30 days before Sep 30: just outside the window
            "2026-09-01T10:00:00Z", // 29 days before: the oldest day kept
            "2026-09-30T01:00:00Z", "2026-09-30T02:00:00Z", "2026-09-30T03:00:00Z",
            "2026-09-30T04:00:00Z", "2026-09-30T05:00:00Z", "2026-09-30T06:00:00Z",
        ])

        #expect(try remainingFiles(store) == Set([
            "2026-09-30T06:00:00Z", "2026-09-30T05:00:00Z", "2026-09-30T04:00:00Z",
            "2026-09-30T03:00:00Z", "2026-09-30T02:00:00Z",
            "2026-09-01T10:00:00Z",
        ].map(snapshotName)))
    }

    /// Days follow the store's calendar, not UTC: a 10 PM Pacific snapshot
    /// is already the next day in UTC (and in its filename), but must count
    /// toward the local day it was taken. The calendar's time zone is set
    /// explicitly, so this doesn't depend on the machine running the test.
    @Test func eveningSnapshotCountsTowardLocalDay() throws {
        var pacific = Calendar(identifier: .gregorian)
        pacific.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        // maxSnapshots 1 isolates the per-day rule.
        let store = try makeRetentionStore(maxSnapshots: 1, calendar: pacific)
        try launch(store, at: [
            "2026-09-20T16:00:00Z", // Sep 20, 9 AM PDT
            "2026-09-21T05:00:00Z", // Sep 20, 10 PM PDT — Sep 21 in UTC
            "2026-09-21T18:00:00Z", // Sep 21, 11 AM PDT
            "2026-09-30T16:00:00Z", // Sep 30, 9 AM PDT
        ])

        // By UTC days, the 10 PM snapshot would lose Sep 21 to the 11 AM one
        // and the 9 AM Sep 20 snapshot would be kept instead.
        #expect(try remainingFiles(store) == Set([
            "2026-09-21T05:00:00Z", // newest on Sep 20 local
            "2026-09-21T18:00:00Z", // newest on Sep 21 local
            "2026-09-30T16:00:00Z", // newest on Sep 30 local
        ].map(snapshotName)))
    }

    @Test func unrelatedFilesInSnapshotsFolderSurvive() throws {
        let store = try makeRetentionStore()
        try FileManager.default.createDirectory(at: store.snapshotsDirectory, withIntermediateDirectories: true)
        let unrelated = [
            "notes.txt",
            "homelog-manual-backup.sqlite",
            "homelog-2026-01-01T00-00-00Z.sqlite-journal",
            "other-2026-01-01T00-00-00Z.sqlite",
        ]
        for name in unrelated {
            try "keep me".data(using: .utf8)!.write(to: store.snapshotsDirectory.appendingPathComponent(name))
        }

        let launches = (1...8).map { String(format: "2026-09-30T%02d:00:00Z", $0) }
        try launch(store, at: launches)

        #expect(try remainingFiles(store) == Set(unrelated).union(launches.suffix(5).map(snapshotName)))
    }

    /// `copyItem` preserves the database's modification date, so file
    /// metadata says nothing about when a snapshot was taken. Give the files
    /// modification dates in the *opposite* order to their names and make
    /// sure the names win.
    @Test func ageComesFromFilenameNotModificationDate() throws {
        let store = try makeRetentionStore()
        try FileManager.default.createDirectory(at: store.snapshotsDirectory, withIntermediateDirectories: true)
        for hour in 1...6 {
            let url = store.snapshotsDirectory.appendingPathComponent(
                snapshotName(String(format: "2026-09-30T%02d:00:00Z", hour))
            )
            try "db".data(using: .utf8)!.write(to: url)
            try FileManager.default.setAttributes(
                [.modificationDate: at("2026-09-30T12:00:00Z").addingTimeInterval(Double(-hour) * 3600)],
                ofItemAtPath: url.path
            )
        }

        try launch(store, at: ["2026-09-30T07:00:00Z"])

        #expect(try remainingFiles(store) == Set((3...7).map {
            snapshotName(String(format: "2026-09-30T%02d:00:00Z", $0))
        }))
    }

    @Test func snapshotFilenameParsing() {
        #expect(SharedStore.snapshotDate(fromFilename: "homelog-2026-09-30T16-21-46Z.sqlite") == at("2026-09-30T16:21:46Z"))
        #expect(SharedStore.snapshotDate(fromFilename: "homelog-2026-13-30T16-21-46Z.sqlite") == nil)
        #expect(SharedStore.snapshotDate(fromFilename: "homelog.sqlite") == nil)
        #expect(SharedStore.snapshotDate(fromFilename: "homelog-2026-09-30T16-21-46Z.sqlite.bak") == nil)
    }

    @Test func detectConflictedCopies() throws {
        let store = makeStore()
        try "primary".data(using: .utf8)!.write(to: store.databaseURL)
        let conflictedCopy = tempDir.appendingPathComponent("homelog 2.sqlite")
        try "conflicted".data(using: .utf8)!.write(to: conflictedCopy)

        let found = try store.detectConflictedCopies()
        // Compare filenames, not full URLs: macOS resolves /var to /private/var
        // inconsistently depending on how a path was constructed, which is a
        // platform quirk this test shouldn't be sensitive to.
        #expect(found.map(\.lastPathComponent) == [conflictedCopy.lastPathComponent])
    }

    @Test func noConflictedCopiesWhenOnlyPrimaryExists() throws {
        let store = makeStore()
        try "primary".data(using: .utf8)!.write(to: store.databaseURL)

        #expect(try store.detectConflictedCopies() == [])
    }
}
