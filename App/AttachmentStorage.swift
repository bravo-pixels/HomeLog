import Foundation

/// File-I/O side of Attachments — the AppKit/Foundation-only counterpart to
/// the `Receipt`/`Attachment` DB rows (HomeLogCore). Kept in the app target
/// rather than HomeLogCore for the same reason folder-bookmark handling is
/// (see `AppModel`'s own doc comment) — this needs the already-security-
/// scoped database folder URL, a macOS/App-layer concern, not a portable one.
///
/// Mirrors `lib/storage.ts` from the reference: files live in a subfolder
/// next to the database (`data/uploads/` there, `attachments/` here — same
/// idea, adapted to a user-chosen folder instead of a fixed server path),
/// named by a fresh UUID with the original extension preserved, DB rows only
/// ever store the stored filename, never the bytes.
enum AttachmentStorage {
    /// Matches `lib/storage.ts`'s `MAX_FILE_SIZE` exactly.
    static let maxFileSize = 15 * 1024 * 1024

    /// Extension → MIME type, matching the reference's `ALLOWED_MIME_TYPES`
    /// (`lib/storage.ts`) exactly so stored values stay cross-compatible
    /// with the Next.js app's own data.
    static let mimeTypesByExtension: [String: String] = [
        "pdf": "application/pdf",
        "jpg": "image/jpeg",
        "jpeg": "image/jpeg",
        "png": "image/png",
        "heic": "image/heic",
        "webp": "image/webp",
        "doc": "application/msword",
        "docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        "txt": "text/plain",
        "xls": "application/vnd.ms-excel",
        "xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    ]

    static var allowedExtensions: [String] { Array(mimeTypesByExtension.keys) }

    enum StorageError: LocalizedError {
        case unsupportedType(String)
        case tooLarge

        var errorDescription: String? {
            switch self {
            case .unsupportedType(let ext):
                "File type \".\(ext)\" isn't supported."
            case .tooLarge:
                "File exceeds the 15MB limit."
            }
        }
    }

    private static func attachmentsFolder(in databaseFolderURL: URL) -> URL {
        databaseFolderURL.appendingPathComponent("attachments", isDirectory: true)
    }

    /// Copies `sourceURL`'s bytes into `<databaseFolderURL>/attachments/`
    /// under a fresh UUID-based name, matching `saveUploadedFile`. Returns
    /// everything needed to build a `Receipt` row.
    static func saveFile(
        from sourceURL: URL, into databaseFolderURL: URL
    ) throws -> (storedName: String, originalName: String, mimeType: String, size: Int) {
        let ext = sourceURL.pathExtension.lowercased()
        guard let mimeType = mimeTypesByExtension[ext] else {
            throw StorageError.unsupportedType(ext)
        }
        let resourceValues = try sourceURL.resourceValues(forKeys: [.fileSizeKey])
        let size = resourceValues.fileSize ?? 0
        guard size <= maxFileSize else { throw StorageError.tooLarge }

        let folder = attachmentsFolder(in: databaseFolderURL)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let storedName = "\(UUID().uuidString).\(ext)"
        try FileManager.default.copyItem(at: sourceURL, to: folder.appendingPathComponent(storedName))

        return (storedName, sourceURL.lastPathComponent, mimeType, size)
    }

    /// Where a stored file lives, or nil if `storedName` isn't a single plain
    /// file name. The name comes from the database, which sits in a synced
    /// folder and could have been edited elsewhere: a name like
    /// `../../Applications/X.app` must never be opened or moved.
    static func fileURL(for storedName: String, in databaseFolderURL: URL) -> URL? {
        guard isPlainFileName(storedName) else { return nil }
        return attachmentsFolder(in: databaseFolderURL).appendingPathComponent(storedName)
    }

    static func isPlainFileName(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".."
            && !name.contains("/") && !name.contains(":") && !name.contains("\0")
    }

    /// Moves a stored file to the Trash under the name it was uploaded as,
    /// rather than deleting it (deviation #13): a database snapshot can bring
    /// a deleted row back, but not a deleted file. Best-effort — a file that
    /// can't be trashed stays in `attachments/` under its stored name,
    /// unreferenced but harmless. Returns where it landed in the Trash.
    @discardableResult
    static func trashFile(storedName: String, originalName: String, in databaseFolderURL: URL) -> URL? {
        let fileManager = FileManager.default
        guard let storedURL = fileURL(for: storedName, in: databaseFolderURL) else { return nil }
        // The rename happens in a private staging folder (same volume, so it's
        // a rename, not a copy): another file in attachments/ could already
        // have the original name.
        let staging = attachmentsFolder(in: databaseFolderURL)
            .appendingPathComponent(".trashing-\(UUID().uuidString)", isDirectory: true)
        let namedURL = staging.appendingPathComponent(trashName(for: originalName, fallback: storedName))
        do {
            try fileManager.createDirectory(at: staging, withIntermediateDirectories: false)
            try fileManager.moveItem(at: storedURL, to: namedURL)
        } catch {
            removeIfEmpty(staging)
            return nil
        }

        var trashedURL: NSURL?
        do {
            try fileManager.trashItem(at: namedURL, resultingItemURL: &trashedURL)
        } catch {
            try? fileManager.moveItem(at: namedURL, to: storedURL)
        }
        removeIfEmpty(staging)
        return trashedURL as URL?
    }

    /// The original name, made safe as a single file name (no path
    /// separators); the stored name if nothing usable is left.
    static func trashName(for originalName: String, fallback: String) -> String {
        let cleaned = originalName
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty || cleaned == "." || cleaned == ".." ? fallback : cleaned
    }

    /// Never removes a folder with anything left in it, so a file that
    /// couldn't be moved back is never lost along with the staging folder.
    private static func removeIfEmpty(_ folder: URL) {
        guard let contents = try? FileManager.default.contentsOfDirectory(atPath: folder.path), contents.isEmpty else {
            return
        }
        try? FileManager.default.removeItem(at: folder)
    }
}
