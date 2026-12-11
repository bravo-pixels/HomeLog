import Foundation
import Testing
import HomeLogCore
@testable import HomeLog

/// Deletes move freed attachment files out of `attachments/` (to the Trash)
/// only once the delete has committed (deviation #13).
@MainActor
@Suite struct AttachmentCleanupTests {
    /// A fresh, empty folder inside the sandboxed test host's temporary
    /// directory.
    private static func makeFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("AttachmentCleanupTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func attachmentFiles(in folder: URL) -> [String] {
        let attachments = folder.appendingPathComponent("attachments", isDirectory: true)
        return (try? FileManager.default.contentsOfDirectory(atPath: attachments.path)) ?? []
    }

    @Test func systemDeleteMovesItsFilesOutOfAttachments() throws {
        let folder = try Self.makeFolder()
        let model = AppModel(openSavedFolder: false)
        model.open(folderURL: folder)

        model.addSystem(name: "HVAC", description: "", notes: "", icon: nil)
        let system = try #require(model.allSystems.first)
        model.selectSystem(system.id)
        model.addServiceRecord(title: "Repair", datePerformed: Date(), cost: nil, recordType: "service", notes: "")
        let record = try #require(model.serviceRecords.first)

        let source = folder.appendingPathComponent("invoice.pdf")
        try Data("%PDF-1.4".utf8).write(to: source)
        try model.addAttachment(fileURL: source, serviceRecordId: record.id)
        #expect(Self.attachmentFiles(in: folder).count == 1)

        model.deleteSystem(id: system.id)

        #expect(model.writeError == nil)
        #expect(Self.attachmentFiles(in: folder).isEmpty)
    }

    /// Trashed files keep the name they were uploaded as; two with the same
    /// name both reach the Trash, and the staging folder doesn't linger.
    @Test func trashedFilesKeepTheirOriginalName() throws {
        let folder = try Self.makeFolder()
        let attachments = folder.appendingPathComponent("attachments", isDirectory: true)
        try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
        let marker = UUID().uuidString
        let originalName = "Invoice \(marker).pdf"

        var trashed: [URL] = []
        for _ in 0..<2 {
            let storedName = "\(UUID().uuidString).pdf"
            try Data("%PDF-1.4".utf8).write(to: attachments.appendingPathComponent(storedName))
            trashed.append(try #require(
                AttachmentStorage.trashFile(storedName: storedName, originalName: originalName, in: folder)
            ))
        }

        #expect(trashed[0].lastPathComponent == originalName)
        #expect(trashed[1].lastPathComponent.hasPrefix("Invoice \(marker)"))
        #expect(trashed[0] != trashed[1])
        #expect(trashed.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        #expect(Self.attachmentFiles(in: folder).isEmpty)

        // Don't leave test files in the Trash.
        for url in trashed { try? FileManager.default.removeItem(at: url) }
    }

    @Test func trashNameIsASingleSafeFileName() {
        #expect(AttachmentStorage.trashName(for: "a/b:c.pdf", fallback: "x.pdf") == "a-b-c.pdf")
        #expect(AttachmentStorage.trashName(for: "  ", fallback: "x.pdf") == "x.pdf")
        #expect(AttachmentStorage.trashName(for: "..", fallback: "x.pdf") == "x.pdf")
    }

    /// Stored names come from the database, so one that reaches outside
    /// `attachments/` is refused rather than opened or moved.
    @Test func storedNamesOutsideAttachmentsAreRefused() throws {
        let folder = try Self.makeFolder()
        let url = try #require(AttachmentStorage.fileURL(for: "A1B2.pdf", in: folder))
        #expect(url.deletingLastPathComponent().lastPathComponent == "attachments")
        for name in ["", ".", "..", "../homelog.sqlite", "../../Applications/X.app", "/etc/hosts", "a:b"] {
            #expect(AttachmentStorage.fileURL(for: name, in: folder) == nil, "\(name)")
            #expect(AttachmentStorage.trashFile(storedName: name, originalName: "x.pdf", in: folder) == nil, "\(name)")
        }
    }
}
