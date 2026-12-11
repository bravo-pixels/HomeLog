import Foundation
import Testing
import GRDB
@testable import HomeLogCore

/// `DataExport` on the step 4 seed data (records r1–r4, tasks t1–t4,
/// services sv1–sv2, contractors c1–c2, both linked).
@Suite struct DataExportTests {
    private static func lines(_ csv: String) -> [String] {
        csv.components(separatedBy: "\r\n").dropLast().map { $0 }
    }

    private static func export(_ database: AppDatabase) throws -> String {
        try database.dbQueue.read(DataExport.csv)
    }

    @Test func headerAndLineEndings() throws {
        let csv = try Self.export(DeleteRulesTests.seededDatabase())
        #expect(csv.hasPrefix(
            "Type,System,Item,Service,Make,Model,Serial Number,Install Date,Title,Description,"
                + "Date Performed / Due,Cost,Contractor,Contractor Company,Contractor Phone,Contractor Email,"
                + "Next Due Date,Repeat Interval,Status,Receipts\r\n"
        ))
        #expect(csv.hasSuffix("\r\n"))
        #expect(!csv.replacingOccurrences(of: "\r\n", with: "").contains("\n"))
    }

    @Test func rowTypesInReferenceOrder() throws {
        let rows = Self.lines(try Self.export(DeleteRulesTests.seededDatabase())).dropFirst()
        let types = rows.map { String($0.prefix { $0 != "," }) }
        #expect(types == Array(repeating: "Service Record", count: 4)
            + Array(repeating: "Task", count: 4)
            + Array(repeating: "Service", count: 2))
    }

    @Test func recordRowsCarryReceiptCountsAndNumbers() throws {
        let rows = Self.lines(try Self.export(DeleteRulesTests.seededDatabase()))
        // HVAC (s1) sorts before Plumbing; within it, no-item records first,
        // then Furnace; newest first.
        #expect(rows[1] == "Service Record,HVAC,,Tune-up,,,,,Spring tune-up,,2026-03-04,150,,,,,,,,0")
        #expect(rows[2] == "Service Record,HVAC,,,,,,,Whole-house filter,,2026-01-02,40,Ann,Air Co,,,2026-07-02,,,0")
        #expect(rows[3] == "Service Record,HVAC,Furnace,,,,,,Furnace repair,,2026-02-03,300,,,,,,,,1")
        #expect(rows[4] == "Service Record,Plumbing,Water Heater,,,,,,Heater anode,,2026-04-05,60,Pipe Co,Pipe Co,,,,,,1")
    }

    @Test func taskAndServiceRows() throws {
        let rows = Self.lines(try Self.export(DeleteRulesTests.seededDatabase()))
        #expect(rows.contains("Task,HVAC,,,,,,,Change filter,,2026-10-01,,Ann,Air Co,,,,every 3 months,upcoming,"))
        #expect(rows.contains("Service,HVAC,,Tune-up,,,,,Tune-up,,,,Ann,Air Co,,,,,,"))
        #expect(rows.contains("Service,Plumbing,,Flush,,,,,Flush,,,,,,,,,,,"))
    }

    @Test func unlinkedContractorGetsItsOwnRow() throws {
        let database = try DeleteRulesTests.seededDatabase()
        try database.dbQueue.write { db in
            try db.execute(sql: """
                INSERT INTO contractors (id, name, company, phone, email, specialty)
                VALUES ('c3', 'Bo', 'Roof Co', '555-0100', 'bo@example.com', 'Roofing')
                """)
        }
        let rows = Self.lines(try Self.export(database))
        #expect(rows.last == "Contractor (unlinked),,,,,,,,Bo,Roofing,,,Bo,Roof Co,555-0100,bo@example.com,,,,")
    }

    @Test func escapingMatchesReference() {
        #expect(DataExport.escape("plain") == "plain")
        #expect(DataExport.escape("a,b") == "\"a,b\"")
        #expect(DataExport.escape("say \"hi\"") == "\"say \"\"hi\"\"\"")
        #expect(DataExport.escape("line\nbreak") == "\"line\nbreak\"")
        #expect(DataExport.escape("windows\r\nbreak") == "\"windows\r\nbreak\"")
        #expect(DataExport.escape("lone\rreturn") == "lone\rreturn")
    }

    @Test func numbersPrintLikeJavaScript() {
        #expect(DataExport.format(150.0.databaseValue) == "150")
        #expect(DataExport.format(1012.2.databaseValue) == "1012.2")
        #expect(DataExport.format(17.16.databaseValue) == "17.16")
        #expect(DataExport.format(Int64(3).databaseValue) == "3")
        #expect(DataExport.format(.null) == "")
    }

    @Test func filenameUsesLocalDate() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        // 2026-10-01 20:00 in Los Angeles is already 2026-10-02 in UTC.
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 1, hour: 20)))
        #expect(DataExport.filename(for: date, calendar: calendar) == "homelog-export-2026-10-01.csv")
    }
}
