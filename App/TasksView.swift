import SwiftUI
import HomeLogCore

/// Global, cross-system Tasks destination — ported from the old app's
/// `/tasks` page. Unlike TasksListView (the per-system Tasks tab nested
/// under a selected System), this shows every task across every system in
/// one flat, filterable, searchable list, since that's the old app's
/// top-level Tasks page rather than a system drill-down.
struct TasksView: View {
    @Environment(AppModel.self) private var appModel
    @State private var isAddingTask = false
    @State private var editingTask: MaintenanceTask?
    @State private var editingRecord: ServiceRecord?
    @State private var search = ""
    @State private var filter: TaskFilter = .all

    /// Not `private` — `AppModel.pendingTasksFilter` deep-links here (e.g.
    /// from a Dashboard stat tile), the same pattern `SystemDetailTab` uses
    /// for System-card deep links.
    enum TaskFilter: String, CaseIterable, Identifiable {
        case all, overdue, upcoming, done
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
    }

    /// Merges tasks and due service records into one list for the
    /// Overdue/Upcoming/All tabs, so a due service isn't only visible on the
    /// Dashboard tile and then invisible everywhere else. `.done` has no
    /// service case — service records have no status/completion concept,
    /// only a superseding next record (see `AppModel.latestDueServiceRecords(from:)`).
    private enum ScheduledEntry: Identifiable {
        case task(TaskWithContext)
        case service(DueServiceRecordEntry)

        var id: String {
            switch self {
            case .task(let entry): "task-\(entry.id)"
            case .service(let entry): "service-\(entry.id)"
            }
        }

        var sortKey: String {
            switch self {
            case .task(let entry): entry.task.dueDate ?? ""
            case .service(let entry): entry.record.nextDueDate ?? ""
            }
        }
    }

    private var today: Date { Calendar.current.startOfDay(for: Date()) }

    private func isOverdue(_ entry: TaskWithContext) -> Bool {
        guard entry.task.status != "done", let dueDate = entry.task.dueDate.flatMap({ Recurrence.parseDueDate($0) }) else { return false }
        return dueDate < today
    }

    private func isOverdue(_ entry: DueServiceRecordEntry) -> Bool {
        guard let dueDate = entry.record.nextDueDate.flatMap({ Recurrence.parseDueDate($0) }) else { return false }
        return dueDate < today
    }

    private var overdueCount: Int {
        appModel.allTasksWithContext.count { isOverdue($0) }
            + appModel.allDueServiceRecordsWithContext.count { isOverdue($0) }
    }

    private var emptyMessage: String {
        let trimmedSearch = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSearch.isEmpty { return "No results match \"\(trimmedSearch)\"" }
        switch filter {
        case .all: return "Nothing here yet. Add tasks from an item, or set a next due date on a service record."
        case .overdue: return "No overdue items."
        case .upcoming: return "No upcoming items."
        case .done: return "No completed tasks."
        }
    }

    private var filtered: [ScheduledEntry] {
        var entries: [ScheduledEntry]
        switch filter {
        case .all:
            entries = appModel.allTasksWithContext.map(ScheduledEntry.task)
                + appModel.allDueServiceRecordsWithContext.map(ScheduledEntry.service)
        case .overdue:
            entries = appModel.allTasksWithContext.filter { isOverdue($0) }.map(ScheduledEntry.task)
                + appModel.allDueServiceRecordsWithContext.filter { isOverdue($0) }.map(ScheduledEntry.service)
        case .upcoming:
            entries = appModel.allTasksWithContext.filter { $0.task.status != "done" && !isOverdue($0) }.map(ScheduledEntry.task)
                + appModel.allDueServiceRecordsWithContext.filter { !isOverdue($0) }.map(ScheduledEntry.service)
        case .done:
            entries = appModel.allTasksWithContext.filter { $0.task.status == "done" }.map(ScheduledEntry.task)
        }
        entries.sort { $0.sortKey < $1.sortKey }

        let trimmedSearch = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSearch.isEmpty else { return entries }
        let query = trimmedSearch.lowercased()
        return entries.filter { entry in
            switch entry {
            case .task(let e):
                e.task.title.lowercased().contains(query)
                    || e.systemName.lowercased().contains(query)
                    || (e.itemName ?? "").lowercased().contains(query)
                    || (e.serviceName ?? "").lowercased().contains(query)
                    || (e.contractorName ?? "").lowercased().contains(query)
            case .service(let e):
                e.record.title.lowercased().contains(query)
                    || e.systemName.lowercased().contains(query)
                    || (e.itemName ?? "").lowercased().contains(query)
                    || (e.serviceName ?? "").lowercased().contains(query)
                    || (e.contractorName ?? "").lowercased().contains(query)
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacingSection) {
                HStack {
                    Text("Tasks")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Theme.textHeading)
                    Spacer()
                    Button {
                        isAddingTask = true
                    } label: {
                        Label("Add Task", systemImage: "plus")
                    }
                    .buttonStyle(.oldAppPrimary)
                }

                TextField("Filter tasks…", text: $search)
                    .textFieldStyle(.roundedBorder)

                HStack(spacing: 8) {
                    ForEach(TaskFilter.allCases) { option in
                        Button(option == .overdue && overdueCount > 0 ? "\(option.label) (\(overdueCount))" : option.label) {
                            filter = option
                        }
                        .buttonStyle(.oldAppFilterChip(isSelected: filter == option))
                    }
                }

                if filtered.isEmpty {
                    CompactEmptyState(emptyMessage)
                } else {
                    VStack(spacing: 8) {
                        ForEach(filtered) { entry in
                            switch entry {
                            case .task(let taskEntry):
                                GlobalTaskRow(
                                    entry: taskEntry, isOverdue: isOverdue(taskEntry),
                                    onEdit: { editingTask = taskEntry.task },
                                    onDelete: { appModel.deleteTask(id: taskEntry.task.id) }
                                )
                            case .service(let serviceEntry):
                                GlobalServiceDueRow(
                                    entry: serviceEntry, isOverdue: isOverdue(serviceEntry),
                                    onEdit: { editingRecord = serviceEntry.record },
                                    onDelete: { appModel.deleteServiceRecord(id: serviceEntry.record.id) }
                                )
                            }
                        }
                    }
                }
            }
            .pageContentWidth()
            .padding(Theme.spacingModal)
        }
        .background(Theme.background)
        .onAppear {
            appModel.loadAllTasks()
            appModel.loadDueServiceRecords()
            if let pending = appModel.pendingTasksFilter {
                filter = pending
                appModel.pendingTasksFilter = nil
            }
        }
        .sheet(isPresented: $isAddingTask) {
            TaskFormSheet(existing: nil, requiresSystemPicker: true)
        }
        .sheet(item: $editingTask) { task in
            TaskFormSheet(existing: task)
        }
        .sheet(item: $editingRecord) { record in
            RecordFormSheet(existing: record)
        }
    }
}

private struct GlobalTaskRow: View {
    @Environment(AppModel.self) private var appModel
    let entry: TaskWithContext
    let isOverdue: Bool
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var isHoveringDelete = false
    @State private var isHoveringTitle = false

    private var task: MaintenanceTask { entry.task }
    private var isDone: Bool { task.status == "done" }

    private var dueDate: Date? {
        task.dueDate.flatMap { Recurrence.parseDueDate($0) }
    }

    private var breadcrumb: String {
        if let itemName = entry.itemName { return "\(entry.systemName) › \(itemName)" }
        if let serviceName = entry.serviceName { return "\(entry.systemName) › \(serviceName)" }
        return entry.systemName
    }

    /// Reference links this breadcrumb to the item/service/system detail
    /// page, in that priority order — confirmed live against the reference's
    /// global Tasks page (`/tasks`), whose breadcrumb links to `/services/{id}`
    /// for a service-attached task.
    private func navigateToBreadcrumbTarget() {
        if let itemId = task.itemId {
            appModel.navigateToItem(itemId)
        } else if let serviceId = task.serviceId {
            appModel.navigateToService(serviceId)
        } else {
            appModel.navigateToSystem(task.systemId)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            TaskCheckbox(isDone: isDone, isOverdue: isOverdue) {
                appModel.toggleTaskStatus(task)
            }
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Button { appModel.navigateToTask(task.id) } label: {
                        Text(task.title)
                            .font(.headline)
                            .strikethrough(isDone)
                            .foregroundStyle(isDone ? Theme.textMuted : (isHoveringTitle ? Theme.accent : Theme.textHeading))
                    }
                    .buttonStyle(.plain)
                    .onHover { isHoveringTitle = $0 }
                    .pointerCursor()
                    Text("Task").badgeStyle(Theme.accent)
                    if isOverdue {
                        Text("Overdue").badgeStyle(Theme.danger)
                    }
                }

                Button(action: navigateToBreadcrumbTarget) {
                    Text(breadcrumb)
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                }
                .buttonStyle(.plain)
                .pointerCursor()

                if let notes = task.description?.strippingHTMLForPreview() {
                    Text(notes)
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(1)
                }

                // Reference puts cost on its own line, separate from the
                // due date/contractor/repeat meta row below.
                if let cost = task.cost {
                    Text(cost, format: .currency(code: "USD"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.success)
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
                    if let contractorName = entry.contractorName {
                        Label(contractorName, systemImage: "person.crop.circle")
                            .foregroundStyle(Theme.textMuted)
                    }
                    let recurrence = Recurrence.describeInterval(task.repeatInterval)
                    if !recurrence.isEmpty {
                        Label(recurrence + Recurrence.describeRepeatEnd(task.repeatEnd), systemImage: "repeat")
                            .foregroundStyle(Theme.textMuted)
                    }
                }
                .font(.caption)
            }

            Spacer()

            HStack(spacing: 12) {
                if !isDone {
                    Button("Edit", action: onEdit)
                        .buttonStyle(.oldAppEditPill)
                }
                Button(action: onDelete) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .foregroundStyle(isHoveringDelete ? Theme.danger : Theme.textTertiary)
                .onHover { isHoveringDelete = $0 }
                .pointerCursor()
            }
        }
        .cardStyle()
    }
}

/// A due service record shown alongside tasks in the merged Overdue/Upcoming/All
/// list — same visual shell as `GlobalTaskRow`, but no checkbox (nothing to
/// toggle: logging the next service record is what "completes" a due
/// service, not a status change). Edit/Delete are inline, matching
/// `GlobalTaskRow`, since sitting right next to task rows in this same
/// merged list made the asymmetry with no inline actions stand out — even
/// though other record rows elsewhere in the app (e.g. the global Records
/// page) are click-to-detail only.
private struct GlobalServiceDueRow: View {
    @Environment(AppModel.self) private var appModel
    let entry: DueServiceRecordEntry
    let isOverdue: Bool
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var isHoveringTitle = false
    @State private var isHoveringDelete = false

    private var record: ServiceRecord { entry.record }

    private var dueDate: Date? {
        record.nextDueDate.flatMap { Recurrence.parseDueDate($0) }
    }

    private var breadcrumb: String {
        if let itemName = entry.itemName { return "\(entry.systemName) › \(itemName)" }
        if let serviceName = entry.serviceName { return "\(entry.systemName) › \(serviceName)" }
        return entry.systemName
    }

    private func navigateToBreadcrumbTarget() {
        if let itemId = record.itemId {
            appModel.navigateToItem(itemId)
        } else if let serviceId = record.serviceId {
            appModel.navigateToService(serviceId)
        } else if let systemId = record.systemId {
            appModel.navigateToSystem(systemId)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Button { appModel.navigateToRecord(record.id) } label: {
                        Text(record.title)
                            .font(.headline)
                            .foregroundStyle(isHoveringTitle ? Theme.accent : Theme.textHeading)
                    }
                    .buttonStyle(.plain)
                    .onHover { isHoveringTitle = $0 }
                    .pointerCursor()
                    Text("Service").badgeStyle(Theme.purple)
                    if isOverdue {
                        Text("Overdue").badgeStyle(Theme.danger)
                    }
                }

                Button(action: navigateToBreadcrumbTarget) {
                    Text(breadcrumb)
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                }
                .buttonStyle(.plain)
                .pointerCursor()

                if let notes = record.description?.strippingHTMLForPreview() {
                    Text(notes)
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(1)
                }

                if let cost = record.cost {
                    Text(cost, format: .currency(code: "USD"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.success)
                }

                HStack(spacing: 8) {
                    if let dueDate {
                        Label {
                            Text(dueDate, style: .date)
                        } icon: {
                            Image(systemName: "calendar")
                        }
                        .foregroundStyle(isOverdue ? Theme.danger : Theme.textMuted)
                    }
                    if let contractorName = entry.contractorName {
                        Label(contractorName, systemImage: "person.crop.circle")
                            .foregroundStyle(Theme.textMuted)
                    }
                    let recurrence = Recurrence.describeInterval(record.repeatInterval)
                    if !recurrence.isEmpty {
                        Label(recurrence, systemImage: "repeat")
                            .foregroundStyle(Theme.textMuted)
                    }
                }
                .font(.caption)
            }

            Spacer()

            HStack(spacing: 12) {
                Button("Edit", action: onEdit)
                    .buttonStyle(.oldAppEditPill)
                Button(action: onDelete) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .foregroundStyle(isHoveringDelete ? Theme.danger : Theme.textTertiary)
                .onHover { isHoveringDelete = $0 }
                .pointerCursor()
            }
        }
        .cardStyle()
    }
}
