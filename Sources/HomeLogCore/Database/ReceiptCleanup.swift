import GRDB

/// Keeps deletes from leaving attachment receipts and files behind.
///
/// Deleting an item, service, task, record or system cascades away its
/// `attachments` link rows (and, for a record, its own `receipts` rows), but
/// nothing removes a receipt whose last link just went, nor its file. The
/// reference app has the same gap (deviation #13).
public enum ReceiptCleanup {
    /// A file whose `receipts` row is gone: its name in `attachments/`, and
    /// the name the user uploaded it as.
    public struct FreedFile: Equatable, Sendable {
        public let storedName: String
        public let originalName: String

        public init(storedName: String, originalName: String) {
            self.storedName = storedName
            self.originalName = originalName
        }
    }

    /// Runs `delete` in the caller's transaction, then deletes the receipts it
    /// left with no links. Returns every file whose receipt the delete
    /// removed — by cascade or by this cleanup — sorted by stored name, so
    /// the caller can remove the files after the transaction commits.
    ///
    /// Only receipts that were in use before the delete (linked, or tied to a
    /// record) are considered, so receipts already orphaned by earlier deletes
    /// are left alone.
    public static func performDelete(_ db: Database, _ delete: () throws -> Void) throws -> [FreedFile] {
        let tracked = try Row.fetchAll(db, sql: """
            SELECT id, filename, original_name FROM receipts r
            WHERE r.service_record_id IS NOT NULL
               OR EXISTS (SELECT 1 FROM attachments a WHERE a.receipt_id = r.id)
            """)
        let filesByID = Dictionary(uniqueKeysWithValues: tracked.map { row -> (String, FreedFile) in
            (row["id"], FreedFile(storedName: row["filename"], originalName: row["original_name"]))
        })

        try delete()

        guard !filesByID.isEmpty else { return [] }
        let ids = Array(filesByID.keys)
        let placeholders = databaseQuestionMarks(count: ids.count)
        // A receipt tied to a record is the record's to keep (or to cascade
        // away with it), even with no links.
        try db.execute(sql: """
            DELETE FROM receipts
            WHERE id IN (\(placeholders))
              AND service_record_id IS NULL
              AND NOT EXISTS (SELECT 1 FROM attachments a WHERE a.receipt_id = receipts.id)
            """, arguments: StatementArguments(ids))

        let remaining = try Set(String.fetchAll(
            db, sql: "SELECT id FROM receipts WHERE id IN (\(placeholders))", arguments: StatementArguments(ids)
        ))
        return filesByID.filter { !remaining.contains($0.key) }.map(\.value).sorted { $0.storedName < $1.storedName }
    }
}

extension AppDatabase {
    /// `ReceiptCleanup.performDelete` in its own write transaction. Returns
    /// the files to remove once this returns (i.e. committed).
    public func deleteCleaningUpReceipts(_ delete: (Database) throws -> Void) throws -> [ReceiptCleanup.FreedFile] {
        try dbQueue.write { db in try ReceiptCleanup.performDelete(db) { try delete(db) } }
    }
}
