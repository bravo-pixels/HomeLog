import GRDB

/// What deleting a system will take with it, for the confirmation dialog.
/// Mirrors the v3 `ON DELETE CASCADE` rules exactly, so the counts match
/// what actually disappears.
public struct SystemDeletionImpact: Equatable, Sendable {
    public var items: Int
    public var services: Int
    public var tasks: Int
    public var records: Int
    /// Attachment link rows removed — a file linked from two places counts twice.
    public var attachments: Int

    public static func fetch(_ db: Database, systemId: String) throws -> SystemDeletionImpact {
        let row = try Row.fetchOne(db, sql: """
            WITH
              doomed_items AS (SELECT id FROM items WHERE system_id = :id),
              doomed_services AS (SELECT id FROM services WHERE system_id = :id),
              doomed_tasks AS (
                SELECT id FROM tasks
                WHERE system_id = :id
                   OR item_id IN doomed_items
                   OR service_id IN doomed_services
              ),
              doomed_records AS (
                SELECT id FROM service_records
                WHERE system_id = :id
                   OR item_id IN doomed_items
                   OR service_id IN doomed_services
              ),
              doomed_receipts AS (
                SELECT id FROM receipts WHERE service_record_id IN doomed_records
              )
            SELECT
              (SELECT count(*) FROM doomed_items) AS items,
              (SELECT count(*) FROM doomed_services) AS services,
              (SELECT count(*) FROM doomed_tasks) AS tasks,
              (SELECT count(*) FROM doomed_records) AS records,
              (SELECT count(*) FROM attachments
                WHERE item_id IN doomed_items
                   OR service_id IN doomed_services
                   OR task_id IN doomed_tasks
                   OR service_record_id IN doomed_records
                   OR receipt_id IN doomed_receipts) AS attachments
            """, arguments: ["id": systemId])!
        return SystemDeletionImpact(
            items: row["items"], services: row["services"], tasks: row["tasks"],
            records: row["records"], attachments: row["attachments"]
        )
    }

    /// Non-zero counts as phrases, e.g. `["3 items", "1 task"]`.
    public var phrases: [String] {
        [
            DeletionImpactFormatting.count(items, "item"),
            DeletionImpactFormatting.count(services, "service"),
            DeletionImpactFormatting.count(tasks, "task"),
            DeletionImpactFormatting.count(records, "record"),
            DeletionImpactFormatting.count(attachments, "attachment"),
        ].compactMap { $0 }
    }

    /// Dialog message: "This deletes 3 items and 1 task. This can't be undone."
    public var message: String {
        let list = DeletionImpactFormatting.join(phrases)
        return list.isEmpty ? "This can't be undone." : "This deletes \(list). This can't be undone."
    }
}

/// Rows that keep a deleted contractor's history (their `contractor_id`
/// becomes NULL under v3's `ON DELETE SET NULL`).
public struct ContractorDeletionImpact: Equatable, Sendable {
    public var services: Int
    public var records: Int
    public var tasks: Int

    public static func fetch(_ db: Database, contractorId: String) throws -> ContractorDeletionImpact {
        let row = try Row.fetchOne(db, sql: """
            SELECT
              (SELECT count(*) FROM services WHERE contractor_id = :id) AS services,
              (SELECT count(*) FROM service_records WHERE contractor_id = :id) AS records,
              (SELECT count(*) FROM tasks WHERE contractor_id = :id) AS tasks
            """, arguments: ["id": contractorId])!
        return ContractorDeletionImpact(services: row["services"], records: row["records"], tasks: row["tasks"])
    }

    /// Dialog message, or nil when nothing references the contractor:
    /// "It stays on 2 services and 1 task, without a contractor."
    public var message: String? {
        let phrases = [
            DeletionImpactFormatting.count(services, "service"),
            DeletionImpactFormatting.count(records, "record"),
            DeletionImpactFormatting.count(tasks, "task"),
        ].compactMap { $0 }
        guard !phrases.isEmpty else { return nil }
        return "It stays on \(DeletionImpactFormatting.join(phrases)), without a contractor."
    }
}

enum DeletionImpactFormatting {
    static func count(_ n: Int, _ noun: String) -> String? {
        n == 0 ? nil : "\(n) \(noun)\(n == 1 ? "" : "s")"
    }

    /// "a", "a and b", "a, b and c".
    static func join(_ parts: [String]) -> String {
        guard parts.count > 1 else { return parts.first ?? "" }
        return parts.dropLast().joined(separator: ", ") + " and " + parts.last!
    }
}
