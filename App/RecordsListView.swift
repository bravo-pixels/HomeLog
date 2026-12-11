import SwiftUI
import HomeLogCore

/// Fourth SystemDetailView tab: service_records logged directly against the
/// system (as opposed to a specific item or service — those linkages exist
/// in the schema but aren't surfaced in this view yet).
struct RecordsListView: View {
    @Environment(AppModel.self) private var appModel
    @Binding var isAddingRecord: Bool
    @State private var editingRecord: ServiceRecord?

    var body: some View {
        // No ScrollView here — SystemDetailPageView's outer ScrollView
        // already wraps the tab content, matching Tasks/Items/Services.
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Spacer()
                Button {
                    isAddingRecord = true
                } label: {
                    Label("Add Record", systemImage: "plus")
                }
                .buttonStyle(.oldAppPrimary)
            }

            if appModel.serviceRecords.isEmpty {
                CompactEmptyState(message: "No service records yet.") {
                    Button("Add Record", action: { isAddingRecord = true })
                        .buttonStyle(.oldAppPrimary)
                }
            } else {
                VStack(spacing: 8) {
                    ForEach(appModel.serviceRecords) { record in
                        RecordRow(
                            record: record,
                            contractorName: contractorName(for: record.contractorId),
                            onEdit: { editingRecord = record }
                        )
                    }
                }
            }
        }
        .sheet(isPresented: $isAddingRecord) {
            RecordFormSheet(existing: nil)
        }
        .sheet(item: $editingRecord) { record in
            RecordFormSheet(existing: record)
        }
    }

    private func contractorName(for id: String?) -> String? {
        guard let id else { return nil }
        return appModel.contractors.first(where: { $0.id == id })?.displayName
    }
}

private struct RecordRow: View {
    let record: ServiceRecord
    let contractorName: String?
    let onEdit: () -> Void

    private var datePerformed: Date? {
        Recurrence.parseDueDate(record.datePerformed)
    }

    private var nextDueDate: Date? {
        record.nextDueDate.flatMap { Recurrence.parseDueDate($0) }
    }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(record.title).font(.headline).foregroundStyle(Theme.textHeading)
                if let description = record.description?.strippingHTMLForPreview() {
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(Theme.richText)
                        .lineLimit(2)
                }
                HStack(spacing: 8) {
                    if let datePerformed {
                        Label { Text(datePerformed, style: .date) } icon: { Image(systemName: "calendar") }
                    }
                    if let contractorName {
                        Label(contractorName, systemImage: "person.crop.circle")
                    }
                    if let nextDueDate {
                        Label {
                            Text("Next: \(nextDueDate.formatted(date: .abbreviated, time: .omitted))")
                        } icon: {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                    }
                    let recurrence = Recurrence.describeInterval(record.repeatInterval)
                    if !recurrence.isEmpty {
                        Label(recurrence, systemImage: "repeat")
                    }
                }
                .font(.caption)
                .foregroundStyle(Theme.textMuted)
            }
            Spacer()
            // Matches the reference exactly: record cost is plain
            // slate-300 (Theme.richText) here, not the green used for
            // Task costs elsewhere — confirmed from source, not a guess.
            if let cost = record.cost {
                Text(cost, format: .currency(code: "USD"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.richText)
            }
            Button("Edit", action: onEdit)
                .buttonStyle(.oldAppEditPill)
        }
        .cardStyle()
    }
}

struct RecordFormSheet: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    let existing: ServiceRecord?
    var requiresSystemPicker = false
    /// Set when opened from an Item's own detail page ("Log Service") — the
    /// item is implied and fixed, matching the old app's item-detail record
    /// form (no attach-to picker there either).
    var presetItemID: String?
    /// Same idea as `presetItemID`, for opening from a Service's own detail
    /// page ("Log service").
    var presetServiceID: String?
    /// Shows a combined "Item or service (optional)" picker, scoped to
    /// whichever system is picked above — matches the reference's *global*
    /// Records page add form (`app/(app)/records/page.tsx`) and Dashboard's
    /// "Quick add service record" modal (`app/(app)/dashboard/page.tsx`,
    /// confirmed from source — same two-step System-then-Item/Service shape
    /// as the global page's form, not the single flat combined list the
    /// reference's Dashboard modal happens to render its own markup as;
    /// the *constraint* — a record from this flow must end up attached —
    /// is what's matched, not the exact picker mechanics). Every other
    /// entry point (Item/Service detail's "Log service", Spending's "Log
    /// expense") has the attachment implied or absent instead, so this
    /// defaults off.
    var showsAttachmentPicker = false
    /// Reference's Dashboard "Quick add service record" modal requires
    /// picking an item or service — no "system-wide" option at all, unlike
    /// the global Records page's own add form, which leaves it optional.
    /// Only meaningful alongside `showsAttachmentPicker`.
    var requiresAttachmentPicker = false

    /// Mutually-exclusive, mirrors `TaskFormSheet`'s identical picker.
    private enum AttachTarget: Hashable {
        case none
        case item(String)
        case service(String)
    }

    @State private var pickedSystemID: String?
    @State private var title: String
    @State private var datePerformed: Date
    @State private var recordType: String
    @State private var hasCost: Bool
    @State private var cost: String
    @State private var notes: String
    @State private var contractorID: String?
    @State private var hasNextDueDate: Bool
    @State private var nextDueDate: Date
    @State private var repeatInterval: String
    @State private var itemID: String?
    @State private var serviceID: String?
    @State private var availableItems: [Item] = []
    @State private var availableServices: [Service] = []

    init(
        existing: ServiceRecord?, requiresSystemPicker: Bool = false, initialRecordType: String = "service",
        presetItemID: String? = nil, presetServiceID: String? = nil, showsAttachmentPicker: Bool = false,
        requiresAttachmentPicker: Bool = false
    ) {
        self.existing = existing
        self.requiresSystemPicker = requiresSystemPicker
        self.presetItemID = presetItemID
        self.presetServiceID = presetServiceID
        self.showsAttachmentPicker = showsAttachmentPicker
        self.requiresAttachmentPicker = requiresAttachmentPicker
        let existingNextDueDate = existing?.nextDueDate.flatMap { Recurrence.parseDueDate($0) }
        _title = State(initialValue: existing?.title ?? "")
        _datePerformed = State(initialValue: existing.flatMap { Recurrence.parseDueDate($0.datePerformed) } ?? Date())
        _recordType = State(initialValue: existing?.recordType ?? initialRecordType)
        _hasCost = State(initialValue: existing?.cost != nil)
        _cost = State(initialValue: existing?.cost.map { String($0) } ?? "")
        _notes = State(initialValue: existing?.description ?? "")
        _contractorID = State(initialValue: existing?.contractorId)
        _hasNextDueDate = State(initialValue: existingNextDueDate != nil)
        _nextDueDate = State(initialValue: existingNextDueDate ?? Date())
        _repeatInterval = State(initialValue: existing?.repeatInterval ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(existing == nil ? "New Record" : "Edit Record")
                .font(.headline)
                .foregroundStyle(Theme.textHeading)
                .padding([.horizontal, .top])
                .padding(.bottom, 4)

            Form {
                Section {
                    if requiresSystemPicker {
                        Picker("System", selection: $pickedSystemID) {
                            Text("Choose…").tag(String?.none)
                            ForEach(appModel.allSystems) { system in
                                Text(system.name).tag(Optional(system.id))
                            }
                        }
                    }
                    if showsAttachmentPicker {
                        Picker("Item or Service", selection: attachTarget) {
                            Text("No specific item/service").tag(AttachTarget.none)
                            if !availableItems.isEmpty {
                                Section("Items") {
                                    ForEach(availableItems) { item in
                                        Text(item.name).tag(AttachTarget.item(item.id))
                                    }
                                }
                            }
                            if !availableServices.isEmpty {
                                Section("Services") {
                                    ForEach(availableServices) { service in
                                        Text(service.name).tag(AttachTarget.service(service.id))
                                    }
                                }
                            }
                        }
                        .disabled(pickedSystemID == nil)
                    }
                    TextField("Title", text: $title)
                    DatePicker("Date Performed", selection: $datePerformed, displayedComponents: .date)
                    Picker("Type", selection: $recordType) {
                        Text("Service").tag("service")
                        Text("Purchase").tag("purchase")
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Toggle("Cost", isOn: $hasCost.animation())
                    if hasCost {
                        TextField("Amount", text: $cost)
                    }
                    Picker("Contractor", selection: $contractorID) {
                        Text("None / DIY").tag(String?.none)
                        ForEach(appModel.contractors) { contractor in
                            Text(contractor.displayName).tag(Optional(contractor.id))
                        }
                    }
                }

                Section {
                    DateToggleRow(icon: "calendar", title: "Next due date", isEnabled: $hasNextDueDate, date: $nextDueDate)
                    Picker("Repeat", selection: $repeatInterval) {
                        ForEach(Recurrence.simpleIntervals, id: \.value) { option in
                            Text(option.label).tag(option.value)
                        }
                    }
                }

                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 100)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border))
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(.oldAppGhost)
                Button(existing == nil ? "Add" : "Save", action: save)
                    .buttonStyle(.oldAppPrimary)
                    .disabled(
                        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || (requiresSystemPicker && pickedSystemID == nil)
                            || (requiresAttachmentPicker && itemID == nil && serviceID == nil)
                    )
            }
            .padding()
        }
        .frame(width: 460, height: 660)
        .onAppear { reloadAttachOptions() }
        .onChange(of: pickedSystemID) { reloadAttachOptions(resetSelection: true) }
    }

    private var attachTarget: Binding<AttachTarget> {
        Binding(
            get: {
                if let itemID { return .item(itemID) }
                if let serviceID { return .service(serviceID) }
                return .none
            },
            set: { newValue in
                switch newValue {
                case .none: itemID = nil; serviceID = nil
                case .item(let id): itemID = id; serviceID = nil
                case .service(let id): itemID = nil; serviceID = id
                }
            }
        )
    }

    private func reloadAttachOptions(resetSelection: Bool = false) {
        guard showsAttachmentPicker, let pickedSystemID else {
            availableItems = []
            availableServices = []
            return
        }
        availableItems = appModel.items(forSystemID: pickedSystemID)
        availableServices = appModel.services(forSystemID: pickedSystemID)
        if resetSelection {
            itemID = nil
            serviceID = nil
        }
    }

    private func save() {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if requiresSystemPicker {
            guard let pickedSystemID else { return }
            appModel.selectSystem(pickedSystemID)
        }
        if let existing {
            appModel.updateServiceRecord(
                id: existing.id, title: title, datePerformed: datePerformed,
                cost: hasCost ? Double(cost) : nil,
                recordType: recordType, notes: notes,
                contractorId: contractorID,
                nextDueDate: hasNextDueDate ? nextDueDate : nil,
                repeatInterval: repeatInterval,
                itemId: existing.itemId ?? presetItemID,
                serviceId: existing.serviceId ?? presetServiceID
            )
        } else {
            appModel.addServiceRecord(
                title: title, datePerformed: datePerformed,
                cost: hasCost ? Double(cost) : nil,
                recordType: recordType, notes: notes,
                contractorId: contractorID,
                nextDueDate: hasNextDueDate ? nextDueDate : nil,
                repeatInterval: repeatInterval,
                itemId: showsAttachmentPicker ? itemID : presetItemID,
                serviceId: showsAttachmentPicker ? serviceID : presetServiceID
            )
        }
        dismiss()
    }
}
