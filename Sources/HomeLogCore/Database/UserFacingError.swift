import GRDB

/// Text for showing `error` to the user. GRDB's own description appends the
/// failing SQL statement, which means nothing to the user, so database
/// errors use just SQLite's message (e.g. "attempt to write a readonly
/// database").
public func userFacingDescription(of error: any Error) -> String {
    (error as? DatabaseError)?.message ?? error.localizedDescription
}
