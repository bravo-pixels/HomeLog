import Foundation

public struct DeviceLock: Codable, Equatable {
    public var deviceName: String
    public var timestamp: Date

    public init(deviceName: String, timestamp: Date) {
        self.deviceName = deviceName
        self.timestamp = timestamp
    }
}

/// Best-effort safety net for a HomeLog database that lives in a
/// user-controlled sync folder (iCloud Drive, Dropbox, etc.) and may be
/// opened from more than one device.
///
/// This is explicitly *not* a distributed lock — file sync is asynchronous
/// and gives no such primitive, so two devices genuinely can write within
/// the same sync window. What this provides:
///
/// 1. An advisory lock file, so the common case (opening the app on a second
///    device shortly after using it on the first) surfaces a warning instead
///    of silently risking a fork.
/// 2. Local, non-synced snapshots taken before each write session, so a
///    corrupted or conflicted sync has a recovery path.
/// 3. Detection of the renamed "conflicted copy" files iCloud Drive/Dropbox
///    leave behind when they can't auto-merge, so a silent data fork doesn't
///    go unnoticed.
public final class SharedStore {
    public let databaseURL: URL
    public let lockURL: URL
    public let snapshotsDirectory: URL
    /// How many of the newest snapshots are always kept.
    public let maxSnapshots: Int
    /// Beyond `maxSnapshots`, the newest snapshot from each of this many
    /// calendar days (today included) is also kept.
    public let dailySnapshotDays: Int
    /// Decides where calendar days start for the daily-retention rule.
    public let calendar: Calendar

    private let fileManager: FileManager

    public init(
        databaseURL: URL,
        snapshotsDirectory: URL,
        maxSnapshots: Int = 5,
        dailySnapshotDays: Int = 30,
        calendar: Calendar = .current,
        fileManager: FileManager = .default
    ) {
        self.databaseURL = databaseURL
        self.lockURL = databaseURL.deletingLastPathComponent().appendingPathComponent(".homelog.lock")
        self.snapshotsDirectory = snapshotsDirectory
        self.maxSnapshots = maxSnapshots
        self.dailySnapshotDays = dailySnapshotDays
        self.calendar = calendar
        self.fileManager = fileManager
    }

    /// Application Support/HomeLog/Snapshots — deliberately *not* inside the
    /// shared database folder, since snapshots exist to survive that folder
    /// getting corrupted or forked by sync.
    public static func defaultSnapshotsDirectory(fileManager: FileManager = .default) -> URL {
        let base = (try? fileManager.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )) ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("HomeLog", isDirectory: true).appendingPathComponent("Snapshots", isDirectory: true)
    }

    public func currentLock() -> DeviceLock? {
        guard let data = try? Data(contentsOf: lockURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(DeviceLock.self, from: data)
    }

    /// Returns the existing lock only if it belongs to a *different* device
    /// and was written within `staleAfter` seconds. An older lock is assumed
    /// abandoned (app crashed, device slept without releasing) rather than a
    /// live conflict, so it's not surfaced as one.
    public func conflictingLock(currentDevice: String, staleAfter: TimeInterval = 300) -> DeviceLock? {
        guard let lock = currentLock(), lock.deviceName != currentDevice else { return nil }
        guard Date().timeIntervalSince(lock.timestamp) < staleAfter else { return nil }
        return lock
    }

    public func acquireLock(deviceName: String) throws {
        let lock = DeviceLock(deviceName: deviceName, timestamp: Date())
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(lock)
        try data.write(to: lockURL, options: .atomic)
    }

    public func releaseLock() throws {
        guard fileManager.fileExists(atPath: lockURL.path) else { return }
        try fileManager.removeItem(at: lockURL)
    }

    /// Copies the current database file into a local, non-synced snapshots
    /// directory before a write session begins, then prunes old snapshots
    /// (see `snapshotsToPrune`). This is the actual recovery path if a sync
    /// conflict damages the shared copy. `date` names the snapshot and is
    /// "now" for pruning.
    @discardableResult
    public func snapshotBeforeWrite(date: Date = Date()) throws -> URL? {
        guard fileManager.fileExists(atPath: databaseURL.path) else { return nil }
        try fileManager.createDirectory(at: snapshotsDirectory, withIntermediateDirectories: true)

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withTimeZone]
        let stamp = formatter.string(from: date).replacingOccurrences(of: ":", with: "-")
        let destination = snapshotsDirectory.appendingPathComponent("homelog-\(stamp).sqlite")

        try fileManager.copyItem(at: databaseURL, to: destination)
        try pruneSnapshots(now: date)
        return destination
    }

    private func pruneSnapshots(now: Date) throws {
        guard fileManager.fileExists(atPath: snapshotsDirectory.path) else { return }
        let contents = try fileManager.contentsOfDirectory(at: snapshotsDirectory, includingPropertiesForKeys: nil)
        let doomed = Self.snapshotsToPrune(
            contents, now: now, keepRecent: maxSnapshots, keepDailyForDays: dailySnapshotDays, calendar: calendar
        )
        for url in doomed {
            try? fileManager.removeItem(at: url)
        }
    }

    /// The snapshots to delete from `urls`: everything except the
    /// `keepRecent` newest, plus the newest from each of the last
    /// `keepDailyForDays` calendar days (today included).
    ///
    /// Age comes from the timestamp in the filename, never file metadata —
    /// `copyItem` preserves the database's modification date, so that
    /// reflects the last edit, not when the snapshot was taken. Anything not
    /// named like a snapshot (`homelog-<timestamp>.sqlite`) is never
    /// returned, so unrelated files in the folder are never deleted.
    static func snapshotsToPrune(
        _ urls: [URL], now: Date, keepRecent: Int, keepDailyForDays: Int, calendar: Calendar
    ) -> [URL] {
        let snapshots = urls
            .compactMap { url in snapshotDate(fromFilename: url.lastPathComponent).map { (url: url, date: $0) } }
            .sorted { $0.date > $1.date }

        var keep = Set(snapshots.prefix(max(keepRecent, 0)).map(\.url))

        let today = calendar.startOfDay(for: now)
        if keepDailyForDays > 0,
           let earliestDay = calendar.date(byAdding: .day, value: -(keepDailyForDays - 1), to: today) {
            var keptDays = Set<Date>()
            // Newest first, so the first snapshot seen for a day is that day's newest.
            for snapshot in snapshots {
                let day = calendar.startOfDay(for: snapshot.date)
                guard day >= earliestDay, keptDays.insert(day).inserted else { continue }
                keep.insert(snapshot.url)
            }
        }

        return snapshots.map(\.url).filter { !keep.contains($0) }
    }

    /// Parses the UTC timestamp out of a snapshot filename as written by
    /// `snapshotBeforeWrite` — `homelog-2026-09-30T16-21-46Z.sqlite` (ISO
    /// 8601 with the time's colons swapped for dashes). Returns nil for
    /// anything else.
    static func snapshotDate(fromFilename name: String) -> Date? {
        let pattern = /^homelog-(\d{4})-(\d{2})-(\d{2})T(\d{2})-(\d{2})-(\d{2})Z\.sqlite$/
        guard let match = name.wholeMatch(of: pattern) else { return nil }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let components = DateComponents(
            year: Int(match.1), month: Int(match.2), day: Int(match.3),
            hour: Int(match.4), minute: Int(match.5), second: Int(match.6)
        )
        // Round-trip check rejects out-of-range fields (e.g. month 13) that
        // `date(from:)` would otherwise silently roll over.
        guard let date = utc.date(from: components) else { return nil }
        let roundTrip = utc.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        guard roundTrip.year == components.year, roundTrip.month == components.month,
              roundTrip.day == components.day, roundTrip.hour == components.hour,
              roundTrip.minute == components.minute, roundTrip.second == components.second
        else { return nil }
        return date
    }

    /// iCloud Drive and Dropbox both leave behind renamed copies when they
    /// can't auto-merge a conflicting edit (e.g. "homelog 2.sqlite",
    /// "homelog's conflicted copy.sqlite"). Surface these rather than
    /// silently ignoring a fork of the data.
    public func detectConflictedCopies() throws -> [URL] {
        let directory = databaseURL.deletingLastPathComponent()
        let baseName = databaseURL.deletingPathExtension().lastPathComponent
        guard fileManager.fileExists(atPath: directory.path) else { return [] }
        let contents = try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        return contents.filter { url in
            guard url != databaseURL, url.pathExtension == databaseURL.pathExtension else { return false }
            let name = url.deletingPathExtension().lastPathComponent
            return name.hasPrefix(baseName) && name != baseName
        }
    }
}
