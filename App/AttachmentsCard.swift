import SwiftUI
import UniformTypeIdentifiers
import HomeLogCore

/// Shared Attachments card — reused identically on Item/Service/Task/Record
/// detail, mirroring `components/AttachmentList.tsx`, which the reference
/// itself shares across the same four pages. Exactly one of the four owner
/// ids should be passed. `showAttachToItemOption` matches the reference's
/// own prop of the same name — only ever passed `true` from Record detail,
/// surfacing the "also attach to the record's item/service" checkbox.
///
/// Applies only `.cardStyle()` internally, no outer padding — callers add
/// their own spacing, same convention their own Notes/meta card already
/// follows (each detail page's outer layout handles padding differently).
struct AttachmentsCard: View {
    var itemId: String?
    var serviceId: String?
    var serviceRecordId: String?
    var taskId: String?
    var showAttachToItemOption = false

    @Environment(AppModel.self) private var appModel
    @State private var attachments: [AttachmentEntry] = []
    @State private var alsoAttachToItem = true
    @State private var isUploading = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(attachments.isEmpty ? "Attachments" : "Attachments (\(attachments.count))")
                    .font(.caption)
                    .foregroundStyle(Theme.textMuted)
                Spacer()
                Button(isUploading ? "Uploading…" : "+ Add File", action: presentFilePicker)
                    .buttonStyle(.oldAppGhost.compact())
                    .disabled(isUploading)
            }

            // Only Record detail passes showAttachToItemOption; matches the
            // reference's own `{serviceRecordId && showAttachToItemOption && ...}`.
            if serviceRecordId != nil, showAttachToItemOption {
                Toggle(isOn: $alsoAttachToItem) {
                    Text("Also show this file on the item's or service's attachments")
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                }
                .toggleStyle(.checkbox)
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(Theme.danger)
            }

            if attachments.isEmpty {
                Text("No files attached yet.")
                    .font(.caption)
                    .foregroundStyle(Theme.textMuted)
            } else {
                VStack(spacing: 4) {
                    ForEach(attachments) { entry in
                        AttachmentRow(entry: entry, onDelete: { delete(entry) })
                    }
                }
            }
        }
        .cardStyle()
        .onAppear(perform: load)
    }

    private func load() {
        attachments = appModel.loadAttachments(
            itemId: itemId, serviceId: serviceId, serviceRecordId: serviceRecordId, taskId: taskId
        )
    }

    private func presentFilePicker() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = AttachmentStorage.allowedExtensions.compactMap { UTType(filenameExtension: $0) }
        panel.prompt = "Add"
        panel.message = "Choose a file to attach."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        upload(url)
    }

    private func upload(_ url: URL) {
        errorMessage = nil
        isUploading = true
        do {
            try appModel.addAttachment(
                fileURL: url, itemId: itemId, serviceId: serviceId,
                serviceRecordId: serviceRecordId, taskId: taskId,
                alsoAttachToItem: showAttachToItemOption && alsoAttachToItem
            )
            load()
        } catch {
            errorMessage = error.localizedDescription
        }
        isUploading = false
    }

    private func delete(_ entry: AttachmentEntry) {
        appModel.deleteAttachment(id: entry.attachmentId)
        load()
    }
}

private struct AttachmentRow: View {
    let entry: AttachmentEntry
    let onDelete: () -> Void

    @Environment(AppModel.self) private var appModel
    @State private var isHoveringName = false
    @State private var isHoveringDelete = false

    private var icon: String {
        if entry.mimeType == "application/pdf" { return "📄" }
        if entry.mimeType.hasPrefix("image/") { return "🖼" }
        if entry.mimeType.contains("word") { return "📝" }
        if entry.mimeType.contains("sheet") || entry.mimeType.contains("excel") { return "📊" }
        return "📎"
    }

    private var formattedSize: String {
        let bytes = Double(entry.size)
        if entry.size < 1024 { return "\(entry.size) B" }
        if entry.size < 1024 * 1024 { return "\(Int((bytes / 1024).rounded())) KB" }
        return String(format: "%.1f MB", bytes / (1024 * 1024))
    }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                appModel.openAttachment(entry)
            } label: {
                HStack(spacing: 6) {
                    Text(icon)
                    Text(entry.originalName)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(isHoveringName ? Theme.accentDim : Theme.accent)
                    Text(formattedSize)
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                }
                .font(.callout)
            }
            .buttonStyle(.plain)
            .onHover { isHoveringName = $0 }
            .pointerCursor()

            Spacer()

            Button(action: onDelete) {
                Image(systemName: "xmark")
            }
            .buttonStyle(.plain)
            .foregroundStyle(isHoveringDelete ? Theme.danger : Theme.textTertiary)
            .onHover { isHoveringDelete = $0 }
            .pointerCursor()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Theme.textMuted.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
    }
}
