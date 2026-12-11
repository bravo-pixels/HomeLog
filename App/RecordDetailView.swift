import SwiftUI
import HomeLogCore

/// Pushed onto the shared Systems navigation stack — ported from the old
/// app's `/records/[id]`: breadcrumb back to wherever it's attached (item →
/// service → system → fallback to the global Records list), title,
/// **full-size** Edit/Delete (matching Task detail's precedent, confirmed
/// live against the reference — unlike Item/Service detail's compact
/// style), a Notes+field-grid card, and an Attachments card
/// (`AttachmentsCard`, shared with Item/Service/Task detail) — the one
/// context that passes `showAttachToItemOption: true`, matching the
/// reference's own "also show this file on the item's or service's
/// attachments" checkbox.
struct RecordDetailPageView: View {
    let recordID: String

    @Environment(AppModel.self) private var appModel
    @State private var record: ServiceRecord?
    @State private var isEditingRecord = false
    @State private var isShowingDeleteConfirmation = false

    private var attachedItem: Item? {
        record?.itemId.flatMap { appModel.fetchItem(id: $0) }
    }

    private var attachedService: Service? {
        record?.serviceId.flatMap { appModel.fetchService(id: $0) }
    }

    /// Matches the reference's own `COALESCE(item.system_id,
    /// service.system_id, record.system_id)` resolution — a record's own
    /// `system_id` is frequently null when it's attached to an item/service
    /// (confirmed against real imported data, not a hypothetical), since
    /// the system is only ever implied through that attachment.
    private var effectiveSystemID: String? {
        attachedItem?.systemId ?? attachedService?.systemId ?? record?.systemId
    }

    private var systemName: String? {
        effectiveSystemID.flatMap { id in appModel.allSystems.first(where: { $0.id == id })?.name }
    }

    private var itemName: String? { attachedItem?.name }
    private var serviceName: String? { attachedService?.name }

    /// Each ancestor is independently navigable (System *and* Item/Service),
    /// matching the reference's separate `<Link>` per breadcrumb crumb —
    /// not just a single link to the immediate parent.
    private func breadcrumbSegments(for record: ServiceRecord) -> [(label: String, action: () -> Void)] {
        guard let systemName, let effectiveSystemID else { return [] }
        var segments: [(label: String, action: () -> Void)] = [
            (systemName, { appModel.navigateToSystem(effectiveSystemID) })
        ]
        if let itemId = record.itemId, let itemName {
            segments.append((itemName, { appModel.navigateToItem(itemId) }))
        } else if let serviceId = record.serviceId, let serviceName {
            segments.append((serviceName, { appModel.navigateToService(serviceId) }))
        }
        return segments
    }

    private var contractorName: String? {
        guard let id = record?.contractorId else { return nil }
        return appModel.contractors.first { $0.id == id }?.displayName
    }

    private var datePerformed: Date? {
        record.flatMap { Recurrence.parseDueDate($0.datePerformed) }
    }

    private var nextDueDate: Date? {
        record?.nextDueDate.flatMap { Recurrence.parseDueDate($0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                GlobalSearchBar()
                if let record {
                    header(for: record)
                    card(for: record)
                    AttachmentsCard(serviceRecordId: record.id, showAttachToItemOption: true)
                        .padding(.top, 16)
                }
            }
            .pageContentWidth()
            .padding(Theme.spacingModal)
        }
        .background(Theme.background)
        .navigationBarBackButtonHidden(true)
        .onAppear(perform: load)
        // `record` is a one-time local snapshot (`load()`), not a live
        // binding into `appModel` — without `onDismiss: load` here, editing
        // (e.g. adding a note) saved correctly but this page kept showing
        // the pre-edit snapshot until the user navigated away and back.
        .sheet(isPresented: $isEditingRecord, onDismiss: load) {
            if let record { RecordFormSheet(existing: record) }
        }
        .confirmationDialog(
            "Delete this record?",
            isPresented: $isShowingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive, action: delete)
        }
    }

    private func load() {
        record = appModel.fetchServiceRecord(id: recordID)
        if let effectiveSystemID {
            appModel.selectSystem(effectiveSystemID)
        }
    }

    private func delete() {
        guard let record else { return }
        let itemId = record.itemId
        let serviceId = record.serviceId
        let systemID = effectiveSystemID
        appModel.deleteServiceRecord(id: record.id)
        if let itemId {
            appModel.navigateToItem(itemId)
        } else if let serviceId {
            appModel.navigateToService(serviceId)
        } else if let systemID {
            appModel.navigateToSystem(systemID)
        } else {
            appModel.selectedDestination = .records
        }
    }

    @ViewBuilder
    private func header(for record: ServiceRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    let segments = breadcrumbSegments(for: record)
                    if !segments.isEmpty {
                        BreadcrumbBar(segments: segments)
                    }

                    Text(record.title)
                        .font(.title2).bold()
                        .foregroundStyle(Theme.textHeading)
                }
                Spacer()
                Button("Edit") { isEditingRecord = true }
                    .buttonStyle(.oldAppSecondary)
                Button("Delete") { isShowingDeleteConfirmation = true }
                    .buttonStyle(.oldAppGhostDanger)
            }
        }
        .padding(.top, 10)
        .padding(.bottom)
    }

    @ViewBuilder
    private func card(for record: ServiceRecord) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if let notes = record.description, !notes.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Notes").font(.caption).foregroundStyle(Theme.textSecondary)
                    Text(notes).font(.callout).foregroundStyle(Theme.richText)
                }
            }

            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 16) {
                if let datePerformed {
                    metaField("Date Performed", value: datePerformed.formatted(date: .abbreviated, time: .omitted))
                }
                if let cost = record.cost {
                    metaField("Cost", value: cost.formatted(.currency(code: "USD")))
                }
                if let contractorName {
                    metaField("Contractor", value: contractorName)
                }
                if let nextDueDate {
                    metaField("Next Due", value: nextDueDate.formatted(date: .abbreviated, time: .omitted))
                }
                let recurrence = Recurrence.describeInterval(record.repeatInterval)
                if !recurrence.isEmpty {
                    metaField("Repeats", value: recurrence)
                }
            }
        }
        .cardStyle()
    }

    private func metaField(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
            Text(value).font(.subheadline).foregroundStyle(Theme.richText)
        }
    }
}
