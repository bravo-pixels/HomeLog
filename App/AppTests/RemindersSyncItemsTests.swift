import Foundation
import Testing
import HomeLogCore
@testable import HomeLog

/// What the app hands `ReminderSync`: every task (done ones too) and only the
/// latest due record per series, with imported HTML stripped from notes.
/// Never touches EventKit.
@MainActor
@Suite struct RemindersSyncItemsTests {
    private static func makeFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("RemindersSyncItemsTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func tasksAndLatestDueRecords() throws {
        let model = AppModel(openSavedFolder: false)
        model.open(folderURL: try Self.makeFolder())
        model.addSystem(name: "HVAC", description: "", notes: "", icon: nil)
        let system = try #require(model.allSystems.first)
        model.selectSystem(system.id)

        model.addTask(title: "Change filter", dueDate: Date(), dueHasTime: false, repeatInterval: nil, repeatEnd: nil, cost: nil, notes: "<p>Use MERV&nbsp;11</p>")
        model.addTask(title: "Old chore", dueDate: Date(), dueHasTime: false, repeatInterval: nil, repeatEnd: nil, cost: nil, notes: "")
        let done = try #require(model.tasks.first { $0.title == "Old chore" })
        model.toggleTaskStatus(done)

        let day = 24 * 3600.0
        model.addServiceRecord(
            title: "Tune-up", datePerformed: Date().addingTimeInterval(-30 * day), cost: nil, recordType: "service",
            notes: "", nextDueDate: Date().addingTimeInterval(60 * day)
        )
        model.addServiceRecord(
            title: "Tune-up", datePerformed: Date(), cost: nil, recordType: "service",
            notes: "", nextDueDate: Date().addingTimeInterval(90 * day)
        )

        let items = try model.remindersSyncItems()
        let tasks = items.filter { $0.kind == .task }
        let records = items.filter { $0.kind == .record }

        #expect(Set(tasks.map(\.title)) == ["Change filter", "Old chore"])
        #expect(tasks.first { $0.title == "Change filter" }?.notes == "Use MERV 11")
        #expect(tasks.first { $0.title == "Old chore" }?.isDone == true)
        // Only the newer record of the series is due.
        #expect(records.count == 1)
        let newest = try #require(model.serviceRecords.max { $0.datePerformed < $1.datePerformed })
        #expect(records.first?.id == newest.id)
    }
}
