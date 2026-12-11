import Foundation
import Testing
import HomeLogCore
@testable import HomeLog

/// A task's due date is stored with its time only when the user set one,
/// and editing a timed task keeps the time unless the user turns it off.
@MainActor
@Suite struct TaskDueTimeTests {
    private static func makeFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaskDueTimeTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// An open model with one selected system.
    private static func makeModel() throws -> AppModel {
        let model = AppModel(openSavedFolder: false)
        model.open(folderURL: try makeFolder())
        model.addSystem(name: "HVAC", description: "", notes: "", icon: nil)
        let system = try #require(model.allSystems.first)
        model.selectSystem(system.id)
        return model
    }

    /// Oct 3, 2026, 2:30 PM local time.
    private static let dueDate = Calendar.current.date(
        from: DateComponents(year: 2026, month: 10, day: 3, hour: 14, minute: 30)
    )!

    private static func add(to model: AppModel, hasTime: Bool) {
        model.addTask(
            title: "Replace filter", dueDate: dueDate, dueHasTime: hasTime,
            repeatInterval: nil, repeatEnd: nil, cost: nil, notes: ""
        )
    }

    private static func edit(_ task: MaintenanceTask, in model: AppModel, dueDate: Date?, hasTime: Bool) {
        model.updateTask(
            id: task.id, title: task.title, dueDate: dueDate, dueHasTime: hasTime,
            repeatInterval: task.repeatInterval, repeatEnd: task.repeatEnd, cost: task.cost,
            notes: task.description ?? ""
        )
    }

    @Test func addingWithTimeStoresTheTime() throws {
        let model = try Self.makeModel()
        Self.add(to: model, hasTime: true)
        #expect(model.tasks.first?.dueDate == "2026-10-03T14:30")
    }

    @Test func addingWithoutTimeStoresDateOnly() throws {
        let model = try Self.makeModel()
        Self.add(to: model, hasTime: false)
        #expect(model.tasks.first?.dueDate == "2026-10-03")
    }

    @Test func editingTimedTaskKeepsTheTime() throws {
        let model = try Self.makeModel()
        Self.add(to: model, hasTime: true)
        let task = try #require(model.tasks.first)
        // What the edit form does: parse the stored value back, save it unchanged.
        let parsed = try #require(task.dueDate.flatMap { Recurrence.parseDueDate($0) })
        Self.edit(task, in: model, dueDate: parsed, hasTime: true)
        #expect(model.tasks.first?.dueDate == "2026-10-03T14:30")
    }

    @Test func turningTimeOffStoresDateOnly() throws {
        let model = try Self.makeModel()
        Self.add(to: model, hasTime: true)
        let task = try #require(model.tasks.first)
        Self.edit(task, in: model, dueDate: Self.dueDate, hasTime: false)
        #expect(model.tasks.first?.dueDate == "2026-10-03")
    }

    @Test func dueDateTextShowsTimeOnlyWhenSet() {
        var task = MaintenanceTask(title: "Replace filter", systemId: "s")
        task.dueDate = "2026-10-03"
        #expect(task.dueDateText(dateStyle: .abbreviated) == Self.dueDate.formatted(date: .abbreviated, time: .omitted))
        task.dueDate = "2026-10-03T14:30"
        #expect(task.dueDateText(dateStyle: .abbreviated) == Self.dueDate.formatted(date: .abbreviated, time: .shortened))
    }
}
