import Foundation

/// Base directory for test fixtures: `$TMPDIR` when it's set, otherwise
/// `FileManager.default.temporaryDirectory`.
///
/// On macOS, `temporaryDirectory` is the per-user `/var/folders/…/T/` and
/// ignores `$TMPDIR`. Claude Code's sandbox can't write there but does set
/// `$TMPDIR` to a writable folder, so honoring it lets `swift test` run
/// inside the sandbox; everywhere else behavior is unchanged.
func testTemporaryDirectory() -> URL {
    if let tmpdir = ProcessInfo.processInfo.environment["TMPDIR"], !tmpdir.isEmpty {
        return URL(fileURLWithPath: tmpdir, isDirectory: true)
    }
    return FileManager.default.temporaryDirectory
}
