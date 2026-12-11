import Foundation

/// SQLite `datetime('now')` produces `YYYY-MM-DD HH:MM:SS` in UTC. Model default
/// values use this so rows created here are byte-for-byte compatible with rows
/// already in a homelog.db imported from the server.
public enum DatabaseDate {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.timeZone = TimeZone(identifier: "UTC")
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    public static var now: String {
        formatter.string(from: Date())
    }

    public static func string(from date: Date) -> String {
        formatter.string(from: date)
    }
}
