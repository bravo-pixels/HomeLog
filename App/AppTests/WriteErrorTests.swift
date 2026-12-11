import Foundation
import Testing
import HomeLogCore
@testable import HomeLog

/// A failed write after the database is open reports through `writeError`
/// and leaves the app usable, rather than switching to the failure page.
@MainActor
@Suite struct WriteErrorTests {
    /// A fresh, empty folder. The test host is the sandboxed app, so this is
    /// inside its container's temporary directory.
    private static func makeFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("WriteErrorTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func failedWriteSetsWriteErrorAndStaysReady() throws {
        let model = AppModel(openSavedFolder: false)
        model.open(folderURL: try Self.makeFolder())
        guard case .ready = model.state else {
            Issue.record("expected .ready after opening, got \(model.state)")
            return
        }

        model.addSystem(name: "HVAC", description: "", notes: "", icon: nil)
        let system = try #require(model.allSystems.first)
        model.selectSystem(system.id)

        // No such contractor, so the foreign key rejects the insert.
        model.addService(name: "Tune-up", description: "", contractorId: "missing", notes: "")

        guard case .ready = model.state else {
            Issue.record("expected .ready after a failed write, got \(model.state)")
            return
        }
        let message = try #require(model.writeError)
        #expect(message.hasPrefix("Couldn't save:"))
        #expect(!message.contains("INSERT"))
        #expect(model.services.isEmpty)
    }
}
