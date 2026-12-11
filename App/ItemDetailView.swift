import SwiftUI
import HomeLogCore

/// Pushed onto the shared Systems navigation stack — ported from the old
/// app's `/items/[id]`: header (back-to-system, name/make/model, Delete),
/// an Edit button row, a Meta card (serial/install/cost/notes, each shown
/// only when present), an Attachments card (`AttachmentsCard`, shared with
/// Service/Task/Record detail), and an underlined Tasks/Records tab bar.
///
/// Task/Record rows link to their own detail pages (`TaskDetailPageView`/
/// `RecordDetailPageView`), matching the reference's `/tasks/[id]`/
/// `/records/[id]` row links — no separate edit affordance on this tab,
/// exactly like the reference.
struct ItemDetailPageView: View {
    let itemID: String

    @Environment(AppModel.self) private var appModel
    @State private var item: Item?
    @State private var selectedTab: Tab = .tasks
    @State private var isEditingItem = false
    @State private var isShowingDeleteConfirmation = false
    @State private var isAddingTask = false
    @State private var isAddingRecord = false

    private enum Tab {
        case tasks, records
    }

    private var systemName: String? {
        item.flatMap { i in appModel.allSystems.first(where: { $0.id == i.systemId })?.name }
    }

    private var tasksForItem: [MaintenanceTask] {
        guard let item else { return [] }
        return appModel.tasks
            .filter { $0.itemId == item.id && $0.status != "done" }
            .sorted { ($0.dueDate ?? "9999") < ($1.dueDate ?? "9999") }
    }

    private var recordsForItem: [ServiceRecord] {
        guard let item else { return [] }
        return appModel.serviceRecords
            .filter { $0.itemId == item.id }
            .sorted { $0.datePerformed > $1.datePerformed }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GlobalSearchBar()
                .padding(.horizontal)
                .padding(.top)
            if let item {
                header(for: item)
                metaCard(for: item)
                AttachmentsCard(itemId: item.id)
                    .padding(.horizontal)
                    .padding(.bottom, 12)

                HStack(spacing: 20) {
                    TabBarButton(title: "Tasks (\(tasksForItem.count))", isSelected: selectedTab == .tasks) {
                        selectedTab = .tasks
                    }
                    TabBarButton(title: "Records (\(recordsForItem.count))", isSelected: selectedTab == .records) {
                        selectedTab = .records
                    }
                    Spacer()
                }
                .padding(.horizontal)

                Divider().overlay(Theme.borderSubtle)

                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        switch selectedTab {
                        case .tasks: tasksSection
                        case .records: recordsSection
                        }
                    }
                    .padding()
                }
            }
            Spacer(minLength: 0)
        }
        .pageContentWidth()
        .background(Theme.background)
        .navigationBarBackButtonHidden(true)
        .onAppear(perform: load)
        // `item` is a one-time local snapshot (`load()`), not a live binding
        // into `appModel` — without `onDismiss: load` here, edits saved
        // correctly but this page kept showing the pre-edit snapshot until
        // the user navigated away and back (same bug as RecordDetailView).
        .sheet(isPresented: $isEditingItem, onDismiss: load) {
            if let item { ItemFormSheet(existing: item) }
        }
        .sheet(isPresented: $isAddingTask) {
            TaskFormSheet(existing: nil, presetItemID: itemID)
        }
        .sheet(isPresented: $isAddingRecord) {
            RecordFormSheet(existing: nil, presetItemID: itemID)
        }
        .confirmationDialog(
            "Delete \(item?.name ?? "")?",
            isPresented: $isShowingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive, action: delete)
        }
    }

    private func load() {
        item = appModel.fetchItem(id: itemID)
        if let item {
            appModel.selectSystem(item.systemId)
        }
    }

    private func delete() {
        guard let item else { return }
        let systemID = item.systemId
        appModel.deleteItem(id: item.id)
        appModel.navigateToSystem(systemID)
    }

    @ViewBuilder
    private func header(for item: Item) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        appModel.navigateToSystem(item.systemId)
                    } label: {
                        Label(systemName ?? "System", systemImage: "chevron.left")
                            .font(.caption)
                            .foregroundStyle(Theme.textMuted)
                    }
                    .buttonStyle(.plain)
                    .pointerCursor()
                    .padding(.bottom, 10)

                    Text(item.name)
                        .font(.title2).bold()
                        .foregroundStyle(Theme.textHeading)

                    let subtitle = [item.make, item.model].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
                    if !subtitle.isEmpty {
                        Text(subtitle).font(.subheadline).foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer()
                Button("Delete") { isShowingDeleteConfirmation = true }
                    .buttonStyle(.oldAppGhostDanger.compact())
            }
            HStack {
                Spacer()
                Button("Edit item details") { isEditingItem = true }
                    .buttonStyle(.oldAppSecondary.compact())
            }
        }
        .padding()
    }

    @ViewBuilder
    private func metaCard(for item: Item) -> some View {
        let hasNotes = (item.notes?.isEmpty == false)
        if item.serialNumber != nil || item.installDate != nil || item.cost != nil || hasNotes {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 28) {
                    if let serial = item.serialNumber, !serial.isEmpty {
                        metaField("Serial", value: serial)
                    }
                    if let installDate = item.installDate.flatMap({ Recurrence.parseDueDate($0) }) {
                        metaField("Installed", value: installDate.formatted(date: .abbreviated, time: .omitted))
                    }
                    if let cost = item.cost {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Purchase Cost").font(.caption).foregroundStyle(Theme.textSecondary)
                            Text(cost, format: .currency(code: "USD"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.success)
                        }
                    }
                    Spacer(minLength: 0)
                }
                if let notes = item.notes, !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Notes").font(.caption).foregroundStyle(Theme.textSecondary)
                        Text(notes).font(.callout).foregroundStyle(Theme.richText)
                    }
                }
            }
            .cardStyle()
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
    }

    private func metaField(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            // Reference's shared `.label` class is slate-400 (Theme.textSecondary),
            // not the slate-500 (Theme.textMuted) used for e.g. System's Notes
            // label, which is styled with its own distinct, darker class.
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
            Text(value).font(.subheadline).foregroundStyle(Theme.richText)
        }
    }

    private var tasksSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Spacer()
                Button {
                    isAddingTask = true
                } label: {
                    Label("Add Task", systemImage: "plus")
                }
                .buttonStyle(.oldAppPrimary)
            }
            if tasksForItem.isEmpty {
                CompactEmptyState("No upcoming tasks.")
            } else {
                VStack(spacing: 8) {
                    ForEach(tasksForItem) { task in
                        ItemTaskRow(task: task)
                    }
                }
            }
        }
    }

    private var recordsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Spacer()
                Button {
                    isAddingRecord = true
                } label: {
                    Label("Log Service", systemImage: "plus")
                }
                .buttonStyle(.oldAppPrimary)
            }
            if recordsForItem.isEmpty {
                CompactEmptyState("No service records yet.")
            } else {
                VStack(spacing: 8) {
                    ForEach(recordsForItem) { record in
                        ItemRecordRow(record: record)
                            .contentShape(Rectangle())
                            .onTapGesture { appModel.navigateToRecord(record.id) }
                    }
                }
            }
        }
    }
}

/// Title links to `TaskDetailPageView` (matching the old app's item-detail
/// task rows, which link to `/tasks/[id]`) — no edit affordance beyond that
/// and completing, matching the reference exactly. Due-date color is
/// 3-state (red/amber/gray) here specifically, matching this reference
/// page — the global Tasks page and a System's own Tasks tab are 2-state
/// (red/gray) in the reference, so they intentionally don't match this.
private struct ItemTaskRow: View {
    @Environment(AppModel.self) private var appModel
    let task: MaintenanceTask

    @State private var isHoveringTitle = false

    private var isDone: Bool { task.status == "done" }
    private var dueDate: Date? { task.dueDate.flatMap { Recurrence.parseDueDate($0) } }

    private var dueDateColor: Color {
        guard !isDone, let dueDate else { return Theme.textMuted }
        let today = Calendar.current.startOfDay(for: Date())
        if dueDate < today { return Theme.danger }
        let weekOut = Calendar.current.date(byAdding: .day, value: 7, to: today) ?? today
        if dueDate <= weekOut { return Theme.warning }
        return Theme.textMuted
    }

    private var contractorName: String? {
        guard let id = task.contractorId else { return nil }
        return appModel.contractors.first { $0.id == id }?.displayName
    }

    /// The checkbox border itself is only 2-state (red/gray) in the
    /// reference, matching every other task checkbox — the 3-state
    /// red/amber/gray logic above is specific to the due-date *text* color
    /// on this page, not the checkbox.
    private var isOverdue: Bool {
        guard !isDone, let dueDate else { return false }
        return dueDate < Calendar.current.startOfDay(for: Date())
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

                if let notes = task.description?.strippingHTMLForPreview() {
                    Text(notes).font(.caption).foregroundStyle(Theme.textMuted).lineLimit(1)
                }
                if let cost = task.cost {
                    Text(cost, format: .currency(code: "USD"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.success)
                }
                HStack(spacing: 8) {
                    if let dueDateText = task.dueDateText(dateStyle: .long) {
                        Label { Text(dueDateText) } icon: { Image(systemName: "calendar") }
                            .foregroundStyle(dueDateColor)
                    }
                    if let contractorName {
                        Label(contractorName, systemImage: "person.crop.circle")
                    }
                    let recurrence = Recurrence.describeInterval(task.repeatInterval)
                    if !recurrence.isEmpty {
                        Label(recurrence + Recurrence.describeRepeatEnd(task.repeatEnd), systemImage: "repeat")
                    }
                }
                .font(.caption)
                .foregroundStyle(Theme.textMuted)
            }
            Spacer()
        }
        .cardStyle()
    }
}

/// Full-card link to `RecordDetailPageView`, matching the old app's
/// item-detail record rows (`<Link href="/records/[id]">`) — no separate
/// edit affordance on this row, matching the reference (editing an
/// existing record isn't possible from this tab there either, only from
/// the record's own detail page).
private struct ItemRecordRow: View {
    @Environment(AppModel.self) private var appModel
    let record: ServiceRecord

    private var datePerformed: Date? { Recurrence.parseDueDate(record.datePerformed) }
    private var nextDueDate: Date? { record.nextDueDate.flatMap { Recurrence.parseDueDate($0) } }
    private var contractorName: String? {
        guard let id = record.contractorId else { return nil }
        return appModel.contractors.first { $0.id == id }?.displayName
    }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(record.title).font(.headline).foregroundStyle(Theme.textHeading)
                if let notes = record.description?.strippingHTMLForPreview() {
                    // Reference renders this via <RichText>, i.e. Theme.richText,
                    // not the plainer textSecondary used here before.
                    Text(notes).font(.caption).foregroundStyle(Theme.richText).lineLimit(2)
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
            // Reference: record cost is plain slate-300 (Theme.richText),
            // not the green used for Task costs — this was on the wrong
            // token entirely (textSecondary is slate-400).
            if let cost = record.cost {
                Text(cost, format: .currency(code: "USD"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.richText)
            }
        }
        .hoverableCardStyle()
    }
}
