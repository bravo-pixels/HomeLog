import Foundation

/// Wraps file access in `NSFileCoordinator`, which is how Apple expects apps
/// to touch files that live in an iCloud Drive-backed location — it makes
/// sure a read doesn't observe a half-downloaded file mid-sync, and announces
/// writes to other processes (e.g. Finder, other file providers) watching the
/// same file. Note this coordination is an iCloud Drive/Apple file-provider
/// mechanism specifically: a Dropbox-synced folder doesn't participate in it,
/// which is why `SharedStore`'s lock file and snapshots exist as a
/// provider-agnostic backstop.
public enum CoordinatedFileAccess {
    public enum AccessError: Error {
        case coordinationFailed(NSError)
    }

    public static func read<T>(_ url: URL, _ body: (URL) throws -> T) throws -> T {
        var result: Result<T, Error>?
        var coordinatorError: NSError?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordinatorError) { readURL in
            result = Result { try body(readURL) }
        }
        if let coordinatorError {
            throw AccessError.coordinationFailed(coordinatorError)
        }
        return try result!.get()
    }

    public static func write<T>(_ url: URL, _ body: (URL) throws -> T) throws -> T {
        var result: Result<T, Error>?
        var coordinatorError: NSError?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(writingItemAt: url, options: [], error: &coordinatorError) { writeURL in
            result = Result { try body(writeURL) }
        }
        if let coordinatorError {
            throw AccessError.coordinationFailed(coordinatorError)
        }
        return try result!.get()
    }
}
