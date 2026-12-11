import SwiftUI
import HomeLogCore

/// Shown in the detail column once a system is selected. One level deeper
/// than SystemsListView, and richer: due date (parsed via the ported
/// Recurrence logic, red when overdue), recurrence description, cost, and a
/// tap-to-toggle done/upcoming checkbox — not just a name/description row.
struct TasksListView: View {
    private enum Filter: String, CaseIterable, Identifiable {
        case upcoming, all, overdue, done
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
    }

    @Environment(AppModel.self) private var appModel
    @Binding var isAddingTask: Bool
    @State private var editingTask: MaintenanceTask?
    /// Defaults to "upcoming", matching the old app's system-page tasks tab
    /// (the global Tasks page defaults to "all" instead).
    @State private var filter: Filter = .upcoming

    private var today: Date { Calendar.current.startOfDay(for: Date()) }

    private func isOverdue(_ task: MaintenanceTask) -> Bool {
        guard task.status != "done", let dueDate = task.dueDate.flatMap({ Recurrence.parseDueDate($0) }) else { return false }
        return dueDate < today
    }

    private var filteredTasks: [MaintenanceTask] {
        switch filter {
        case .all: appModel.tasks
        case .overdue: appModel.tasks.filter { isOverdue($0) }
        case .upcoming: appModel.tasks.filter { $0.status != "done" && !isOverdue($0) }
        case .done: appModel.tasks.filter { $0.status == "done" }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 8) {
                    ForEach(Filter.allCases) { option in
                        Button(option.label) { filter = option }
                            .buttonStyle(.oldAppFilterChip(isSelected: filter == option))
                    }
                }
                Spacer()
                Button {
                    isAddingTask = true
                } label: {
                    Label("Add Task", systemImage: "plus")
                }
                .buttonStyle(.oldAppPrimary)
            }

            if appModel.tasks.isEmpty {
                CompactEmptyState("No tasks yet for this system.")
            } else if filteredTasks.isEmpty {
                CompactEmptyState("No \(filter.rawValue) tasks.")
            } else {
                VStack(spacing: 8) {
                    ForEach(filteredTasks) { task in
                        TaskRow(task: task, onEdit: { editingTask = task })
                    }
                }
            }
        }
        .sheet(isPresented: $isAddingTask) {
            TaskFormSheet(existing: nil)
        }
        .sheet(item: $editingTask) { task in
            TaskFormSheet(existing: task)
        }
    }
}

private struct TaskRow: View {
    @Environment(AppModel.self) private var appModel
    let task: MaintenanceTask
    let onEdit: () -> Void

    @State private var isHoveringTitle = false

    private var isDone: Bool { task.status == "done" }

    private var dueDate: Date? {
        task.dueDate.flatMap { Recurrence.parseDueDate($0) }
    }

    private var isOverdue: Bool {
        guard !isDone, let dueDate else { return false }
        return dueDate < Calendar.current.startOfDay(for: Date())
    }

    /// Reference shows item/service attachment as its own line right under
    /// the title (📦/🛠 prefix) — separate from the contractor, which lives
    /// in the meta row alongside due date/repeat/cost instead. A task is
    /// attached to an item *or* a service, never both.
    private var attachedItemName: String? {
        guard let itemId = task.itemId else { return nil }
        return appModel.items.first { $0.id == itemId }?.name
    }

    private var attachedServiceName: String? {
        guard let serviceId = task.serviceId else { return nil }
        return appModel.services.first { $0.id == serviceId }?.name
    }

    private var contractorName: String? {
        guard let contractorId = task.contractorId else { return nil }
        return appModel.contractors.first { $0.id == contractorId }?.displayName
    }

    /// `Recurrence.describeRepeatEnd` already includes its own leading
    /// ", " — concatenated directly, matching the reference's
    /// `{describeInterval(...)}{describeRepeatEnd(...)}`.
    private var recurrenceDescription: String {
        Recurrence.describeInterval(task.repeatInterval) + Recurrence.describeRepeatEnd(task.repeatEnd)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            TaskCheckbox(isDone: isDone, isOverdue: isOverdue) {
                appModel.toggleTaskStatus(task)
            }
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3) {
                Button { appModel.navigateToTask(task.id) } label: {
                    Text(task.title)
                        .font(.headline)
                        .strikethrough(isDone)
                        .foregroundStyle(isDone ? Theme.textMuted : (isHoveringTitle ? Theme.accent : Theme.textHeading))
                }
                .buttonStyle(.plain)
                .onHover { isHoveringTitle = $0 }
                .pointerCursor()

                if let attachedItemName {
                    Label(attachedItemName, systemImage: "shippingbox")
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                } else if let attachedServiceName {
                    Label(attachedServiceName, systemImage: "wrench.and.screwdriver")
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                }

                if let description = task.description?.strippingHTMLForPreview() {
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    if let dueDateText = task.dueDateText(dateStyle: .long) {
                        Label {
                            Text(dueDateText)
                        } icon: {
                            Image(systemName: "calendar")
                        }
                        .foregroundStyle(isOverdue ? Theme.danger : Theme.textMuted)
                    }
                    if let contractorName {
                        Label(contractorName, systemImage: "person.crop.circle")
                            .foregroundStyle(Theme.textMuted)
                    }
                    if !recurrenceDescription.isEmpty {
                        Label(recurrenceDescription, systemImage: "repeat")
                            .foregroundStyle(Theme.textMuted)
                    }
                    if let cost = task.cost {
                        Text(cost, format: .currency(code: "USD"))
                            .foregroundStyle(Theme.success)
                    }
                }
                .font(.caption)
            }

            Spacer()

            if !isDone {
                Button("Edit", action: onEdit)
                    .buttonStyle(.oldAppEditPill)
            }
        }
        .cardStyle()
    }
}

/// `requiresSystemPicker`: when opened from a system's own detail page, the
/// target system is already implied by context; when opened from
/// Dashboard's "+Add New" quick-add menu, there's no such context, so a
/// System picker row is shown first and must be chosen before saving.
struct TaskFormSheet: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    let existing: MaintenanceTask?
    var requiresSystemPicker = false
    /// Set when opened from an Item's own detail page — the attachment is
    /// implied and fixed, so the "Attach to" picker is hidden entirely
    /// rather than shown pre-selected (matching the old app's item-detail
    /// Add Task modal, which has no attach-to picker at all).
    var presetItemID: String?
    /// Same idea as `presetItemID`, for opening from a Service's own detail
    /// page — mutually exclusive with it in practice (a sheet is only ever
    /// opened from one detail page at a time).
    var presetServiceID: String?

    /// Mutually-exclusive with `serviceID` — mirrors the old app's single
    /// "Attach to" select, which can point at an item, a service, or
    /// neither (a system-wide task), never both.
    private enum AttachTarget: Hashable {
        case none
        case item(String)
        case service(String)
    }

    @State private var pickedSystemID: String?
    @State private var title: String
    @State private var hasDueDate: Bool
    @State private var hasDueTime: Bool
    @State private var dueDate: Date
    @State private var repeatInterval: String
    @State private var repeatEnd: String
    @State private var hasCost: Bool
    @State private var cost: String
    @State private var notes: String
    @State private var itemID: String?
    @State private var serviceID: String?
    @State private var contractorID: String?
    @State private var availableItems: [Item] = []
    @State private var availableServices: [Service] = []

    init(
        existing: MaintenanceTask?, requiresSystemPicker: Bool = false, presetItemID: String? = nil,
        presetServiceID: String? = nil
    ) {
        self.existing = existing
        self.requiresSystemPicker = requiresSystemPicker
        self.presetItemID = presetItemID
        self.presetServiceID = presetServiceID
        let existingDueDate = existing?.dueDate.flatMap { Recurrence.parseDueDate($0) }
        let existingHasTime = existing?.dueDate.map { Recurrence.dueDateHasTime($0) } ?? false
        _title = State(initialValue: existing?.title ?? "")
        _hasDueDate = State(initialValue: existingDueDate != nil)
        _hasDueTime = State(initialValue: existingHasTime)
        // A task with no time yet gets 9:00 AM preset, so switching Time on
        // starts there; it's only saved if Time is on.
        let initialDueDate = existingDueDate ?? Date()
        _dueDate = State(
            initialValue: existingHasTime
                ? initialDueDate
                : Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: initialDueDate) ?? initialDueDate
        )
        _repeatInterval = State(initialValue: existing?.repeatInterval ?? "")
        _repeatEnd = State(initialValue: existing?.repeatEnd ?? "")
        _hasCost = State(initialValue: existing?.cost != nil)
        _cost = State(initialValue: existing?.cost.map { String($0) } ?? "")
        _notes = State(initialValue: existing?.description ?? "")
        _itemID = State(initialValue: existing?.itemId ?? presetItemID)
        _serviceID = State(initialValue: existing?.serviceId ?? presetServiceID)
        _contractorID = State(initialValue: existing?.contractorId)
    }

    private var effectiveSystemID: String? {
        requiresSystemPicker ? pickedSystemID : (existing?.systemId ?? appModel.selectedSystemID)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(existing == nil ? "New Task" : "Edit Task")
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
                    TextField("Title", text: $title)
                    if presetItemID == nil && presetServiceID == nil {
                        Picker("Attach to", selection: attachTarget) {
                            Text("No specific item/service — system-wide task").tag(AttachTarget.none)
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
                        .disabled(requiresSystemPicker && pickedSystemID == nil)
                    }
                    DateToggleRow(icon: "calendar", title: "Due date", isEnabled: $hasDueDate, date: $dueDate)
                    if hasDueDate {
                        TimeToggleRow(icon: "clock", title: "Time", isEnabled: $hasDueTime, date: $dueDate)
                    }
                }

                // No section title here — RecurrenceEditor's own first row
                // is already labeled "Repeat"; a section header of the same
                // name directly above it just duplicates the word.
                Section {
                    RecurrenceEditor(repeatInterval: $repeatInterval, repeatEnd: $repeatEnd)
                }

                Section {
                    Picker("Contractor", selection: $contractorID) {
                        Text("None").tag(String?.none)
                        ForEach(appModel.contractors) { contractor in
                            Text(contractor.displayName).tag(Optional(contractor.id))
                        }
                    }
                    Toggle("Cost", isOn: $hasCost.animation())
                    if hasCost {
                        TextField("Amount", text: $cost)
                    }
                }

                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 120)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Theme.border)
                        )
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
                    )
            }
            .padding()
        }
        .frame(width: 520, height: 700)
        .onAppear { reloadAttachOptions() }
        .onChange(of: pickedSystemID) { reloadAttachOptions(resetSelection: true) }
        .onChange(of: hasDueDate) { if !hasDueDate { hasDueTime = false } }
    }

    private func reloadAttachOptions(resetSelection: Bool = false) {
        guard let effectiveSystemID else {
            availableItems = []
            availableServices = []
            return
        }
        availableItems = appModel.items(forSystemID: effectiveSystemID)
        availableServices = appModel.services(forSystemID: effectiveSystemID)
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
            appModel.updateTask(
                id: existing.id, title: title,
                dueDate: hasDueDate ? dueDate : nil,
                dueHasTime: hasDueDate && hasDueTime,
                repeatInterval: repeatInterval,
                repeatEnd: repeatEnd,
                cost: hasCost ? Double(cost) : nil,
                notes: notes,
                itemId: itemID,
                serviceId: serviceID,
                contractorId: contractorID
            )
        } else {
            appModel.addTask(
                title: title,
                dueDate: hasDueDate ? dueDate : nil,
                dueHasTime: hasDueDate && hasDueTime,
                repeatInterval: repeatInterval,
                repeatEnd: repeatEnd,
                cost: hasCost ? Double(cost) : nil,
                notes: notes,
                itemId: itemID,
                serviceId: serviceID,
                contractorId: contractorID
            )
        }
        dismiss()
    }
}
