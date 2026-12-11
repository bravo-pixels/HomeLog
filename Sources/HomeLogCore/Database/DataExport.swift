import Foundation
import GRDB

/// The Settings "Export data" CSV — a port of the reference's
/// `app/api/export/route.ts`: same columns, rows, order and escaping, so the
/// two apps produce the same file from the same database.
public enum DataExport {
    public static let headers = [
        "Type", "System", "Item", "Service", "Make", "Model", "Serial Number", "Install Date",
        "Title", "Description", "Date Performed / Due", "Cost", "Contractor",
        "Contractor Company", "Contractor Phone", "Contractor Email",
        "Next Due Date", "Repeat Interval", "Status", "Receipts",
    ]

    /// The whole export: header, then service records, tasks, services, and
    /// contractors not linked to any record or task.
    public static func csv(_ db: Database) throws -> String {
        var csv = row(headers.map(\.databaseValue))

        let records = try Row.fetchAll(db, sql: """
            SELECT sr.*, i.name as item_name, i.make, i.model, i.serial_number, i.install_date,
                   sv.name as service_name,
                   s.name as system_name,
                   COALESCE(c.name, c.company) as contractor_name, c.company as contractor_company,
                   c.phone as contractor_phone, c.email as contractor_email,
                   (SELECT COUNT(*) FROM receipts WHERE service_record_id = sr.id) as receipt_count
            FROM service_records sr
            LEFT JOIN items i ON i.id = sr.item_id
            LEFT JOIN services sv ON sv.id = sr.service_id
            LEFT JOIN systems s ON s.id = COALESCE(i.system_id, sv.system_id, sr.system_id)
            LEFT JOIN contractors c ON c.id = sr.contractor_id
            ORDER BY s.name, i.name, sr.date_performed DESC
            """)
        for r in records {
            csv += row([
                text("Service Record"),
                r["system_name"], r["item_name"], r["service_name"], r["make"], r["model"],
                r["serial_number"], r["install_date"],
                r["title"], r["description"], r["date_performed"], r["cost"],
                r["contractor_name"], r["contractor_company"], r["contractor_phone"], r["contractor_email"],
                r["next_due_date"], r["repeat_interval"], .null,
                r["receipt_count"],
            ])
        }

        let tasks = try Row.fetchAll(db, sql: """
            SELECT t.*, i.name as item_name, i.make, i.model, i.serial_number, i.install_date,
                   sv.name as service_name,
                   s.name as system_name,
                   COALESCE(c.name, c.company) as contractor_name, c.company as contractor_company,
                   c.phone as contractor_phone, c.email as contractor_email
            FROM tasks t
            JOIN systems s ON s.id = t.system_id
            LEFT JOIN items i ON i.id = t.item_id
            LEFT JOIN services sv ON sv.id = t.service_id
            LEFT JOIN contractors c ON c.id = t.contractor_id
            ORDER BY s.name, i.name, t.due_date ASC
            """)
        for t in tasks {
            csv += row([
                text("Task"),
                t["system_name"], t["item_name"], t["service_name"], t["make"], t["model"],
                t["serial_number"], t["install_date"],
                t["title"], t["description"], t["due_date"], .null,
                t["contractor_name"], t["contractor_company"], t["contractor_phone"], t["contractor_email"],
                .null, t["repeat_interval"], t["status"], .null,
            ])
        }

        // Services as their own rows, so ones with no tasks or records yet
        // aren't lost (the reference's reason).
        let services = try Row.fetchAll(db, sql: """
            SELECT sv.*, s.name as system_name,
                   COALESCE(c.name, c.company) as contractor_name, c.company as contractor_company,
                   c.phone as contractor_phone, c.email as contractor_email
            FROM services sv
            JOIN systems s ON s.id = sv.system_id
            LEFT JOIN contractors c ON c.id = sv.contractor_id
            ORDER BY s.name, sv.name
            """)
        for sv in services {
            csv += row([
                text("Service"),
                sv["system_name"], .null, sv["name"], .null, .null, .null, .null,
                sv["name"], sv["description"], .null, .null,
                sv["contractor_name"], sv["contractor_company"], sv["contractor_phone"], sv["contractor_email"],
                .null, .null, .null, .null,
            ])
        }

        // Contractors with no records or tasks, so they're not lost either.
        // No ORDER BY, as in the reference.
        let unlinkedContractors = try Row.fetchAll(db, sql: """
            SELECT c.* FROM contractors c
            WHERE c.id NOT IN (SELECT DISTINCT contractor_id FROM service_records WHERE contractor_id IS NOT NULL)
            AND c.id NOT IN (SELECT DISTINCT contractor_id FROM tasks WHERE contractor_id IS NOT NULL)
            """)
        for c in unlinkedContractors {
            csv += row([
                text("Contractor (unlinked)"),
                .null, .null, .null, .null, .null, .null, .null,
                c["name"], c["specialty"], .null, .null,
                c["name"], c["company"], c["phone"], c["email"],
                .null, .null, .null, .null,
            ])
        }

        return csv
    }

    /// `homelog-export-YYYY-MM-DD.csv`, dated in the local time zone (the
    /// reference uses the UTC date — deviation #14).
    public static func filename(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "homelog-export-%04d-%02d-%02d.csv", parts.year!, parts.month!, parts.day!)
    }

    private static func text(_ value: String) -> DatabaseValue {
        value.databaseValue
    }

    /// The reference's `toCsvRow`: escaped values joined by commas, then CRLF.
    static func row(_ values: [DatabaseValue]) -> String {
        values.map { escape(format($0)) }.joined(separator: ",") + "\r\n"
    }

    /// A value as the reference prints it: better-sqlite3 returns integers
    /// and reals as JS numbers, and `String()` writes whole numbers without
    /// a decimal point.
    static func format(_ value: DatabaseValue) -> String {
        switch value.storage {
        case .null:
            return ""
        case .int64(let int):
            return String(int)
        case .double(let double):
            if double.rounded() == double, abs(double) < 1e15 {
                return String(Int64(double))
            }
            return "\(double)"
        case .string(let string):
            return string
        case .blob(let data):
            return String(decoding: data, as: UTF8.self)
        }
    }

    /// The reference's `csvEscape`: quote only when the value contains a
    /// comma, a double quote or a line feed (not a lone carriage return),
    /// doubling any double quotes. Checks bytes, not Characters: Swift treats
    /// "\r\n" as one Character, which `contains("\n")` wouldn't match.
    static func escape(_ value: String) -> String {
        let needsQuotes = value.utf8.contains { $0 == UInt8(ascii: ",") || $0 == UInt8(ascii: "\"") || $0 == UInt8(ascii: "\n") }
        guard needsQuotes else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
