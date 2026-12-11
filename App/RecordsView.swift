import SwiftUI
import HomeLogCore

/// Global, cross-system Records destination — ported from the old app's
/// `/records` page (titled "Service Records"). Unlike Items/Services, this
/// is a **flat list**, not grouped by system (confirmed from source — no
/// grouping logic in the reference's records page), each row navigating to
/// `RecordDetailPageView`. Shows a running "Total logged" figure once any
/// records exist, matching the reference exactly.
struct RecordsView: View {
    @Environment(AppModel.self) private var appModel
    @State private var isAddingRecord = false
    @State private var search = ""

    private var totalLogged: Double {
        appModel.allRecordsWithContext.reduce(0) { $0 + ($1.record.cost ?? 0) }
    }

    private var filteredRecords: [RecordWithContext] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return appModel.allRecordsWithContext }
        return appModel.allRecordsWithContext.filter { entry in
            entry.record.title.lowercased().contains(query)
                || (entry.itemName ?? "").lowercased().contains(query)
                || (entry.serviceName ?? "").lowercased().contains(query)
                || entry.systemName.lowercased().contains(query)
                || (entry.contractorName ?? "").lowercased().contains(query)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacingSection) {
                HStack {
                    Text("Service Records")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Theme.textHeading)
                    Spacer()
                    Button {
                        isAddingRecord = true
                    } label: {
                        Label("Add Record", systemImage: "plus")
                    }
                    .buttonStyle(.oldAppPrimary)
                }

                if !appModel.allRecordsWithContext.isEmpty {
                    HStack(alignment: .center) {
                        TextField("Filter records…", text: $search)
                            .textFieldStyle(.roundedBorder)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("Total logged").font(.caption).foregroundStyle(Theme.textMuted)
                            Text(totalLogged, format: .currency(code: "USD"))
                                .font(.headline)
                                .foregroundStyle(Theme.textHeading)
                        }
                    }
                }

                if appModel.allRecordsWithContext.isEmpty {
                    CompactEmptyState(message: "No service records yet.") {
                        Text("Add a record with the button above.")
                            .font(.caption)
                            .foregroundStyle(Theme.textMuted)
                    }
                } else if filteredRecords.isEmpty {
                    CompactEmptyState("No records match \"\(search)\".")
                } else {
                    VStack(spacing: 8) {
                        ForEach(filteredRecords) { entry in
                            GlobalRecordRow(entry: entry)
                                .contentShape(Rectangle())
                                .onTapGesture { appModel.navigateToRecord(entry.record.id) }
                        }
                    }
                }
            }
            .pageContentWidth()
            .padding(Theme.spacingModal)
        }
        .background(Theme.background)
        .onAppear { appModel.loadAllRecords() }
        .sheet(isPresented: $isAddingRecord) {
            RecordFormSheet(existing: nil, requiresSystemPicker: true, showsAttachmentPicker: true)
        }
    }
}

private struct GlobalRecordRow: View {
    let entry: RecordWithContext

    private var breadcrumb: String {
        if let itemName = entry.itemName { return "\(entry.systemName) › \(itemName)" }
        if let serviceName = entry.serviceName { return "\(entry.systemName) › \(serviceName)" }
        return entry.systemName
    }

    private var datePerformed: Date? { Recurrence.parseDueDate(entry.record.datePerformed) }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.record.title).font(.headline).foregroundStyle(Theme.textHeading)
                Text(breadcrumb).font(.caption).foregroundStyle(Theme.textMuted)
                HStack(spacing: 8) {
                    if let datePerformed {
                        Label { Text(datePerformed, style: .date) } icon: { Image(systemName: "calendar") }
                    }
                    if let contractorName = entry.contractorName {
                        Label(contractorName, systemImage: "person.crop.circle")
                    }
                }
                .font(.caption)
                .foregroundStyle(Theme.textMuted)
            }
            Spacer()
            if let cost = entry.record.cost {
                Text(cost, format: .currency(code: "USD"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.richText)
            }
        }
        .hoverableCardStyle()
    }
}
