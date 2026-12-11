import SwiftUI
import HomeLogCore

/// Pushed onto the shared Systems navigation stack — ported from the old
/// app's `/tasks/[id]`: breadcrumb (item/service/system, in that priority),
/// title (strikethrough + "Completed" tag when done, "Overdue" badge when
/// applicable), full-size Edit/Delete (unlike Item/Service detail's compact
/// buttons — confirmed by direct comparison against the live reference, not
/// a guess), a Notes+field-grid card with a "Mark complete" action, and an
/// Attachments card (`AttachmentsCard`, shared with Item/Service/Record
/// detail).
struct TaskDetailPageView: View {
    let taskID: String

    @Environment(AppModel.self) private var appModel
    @State private var task: MaintenanceTask?
    @State private var isEditingTask = false
    @State private var isShowingDeleteConfirmation = false

    private var isDone: Bool { task?.status == "done" }

    private var dueDate: Date? {
        task?.dueDate.flatMap { Recurrence.parseDueDate($0) }
    }

    private var isOverdue: Bool {
        guard !isDone, let dueDate else { return false }
        return dueDate < Calendar.current.startOfDay(for: Date())
    }

    private var systemName: String? {
        task.flatMap { t in appModel.allSystems.first(where: { $0.id == t.systemId })?.name }
    }

    private var itemName: String? {
        task?.itemId.flatMap { appModel.fetchItem(id: $0)?.name }
    }

    private var serviceName: String? {
        task?.serviceId.flatMap { appModel.fetchService(id: $0)?.name }
    }

    /// Each ancestor is independently navigable (System *and* Item/Service),
    /// matching the reference's separate `<Link>` per breadcrumb crumb —
    /// not just a single link to the immediate parent.
    private func breadcrumbSegments(for task: MaintenanceTask) -> [(label: String, action: () -> Void)] {
        guard let systemName else { return [] }
        var segments: [(label: String, action: () -> Void)] = [
            (systemName, { appModel.navigateToSystem(task.systemId) })
        ]
        if let itemId = task.itemId, let itemName {
            segments.append((itemName, { appModel.navigateToItem(itemId) }))
        } else if let serviceId = task.serviceId, let serviceName {
            segments.append((serviceName, { appModel.navigateToService(serviceId) }))
        }
        return segments
    }

    private var contractorName: String? {
        guard let id = task?.contractorId else { return nil }
        return appModel.contractors.first { $0.id == id }?.displayName
    }

    private var recurrenceDescription: String {
        guard let task else { return "" }
        return Recurrence.describeInterval(task.repeatInterval) + Recurrence.describeRepeatEnd(task.repeatEnd)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                GlobalSearchBar()
                if let task {
                    header(for: task)
                    card(for: task)
                    AttachmentsCard(taskId: task.id)
                        .padding(.top, 16)
                }
            }
            .pageContentWidth()
            .padding(Theme.spacingModal)
        }
        .background(Theme.background)
        .navigationBarBackButtonHidden(true)
        .onAppear(perform: load)
        // `task` is a one-time local snapshot (`load()`), not a live binding
        // into `appModel` — same stale-snapshot bug as RecordDetailView/
        // ItemDetailView/ServiceDetailView, fixed the same way.
        .sheet(isPresented: $isEditingTask, onDismiss: load) {
            if let task { TaskFormSheet(existing: task) }
        }
        .confirmationDialog(
            "Delete this task?",
            isPresented: $isShowingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive, action: delete)
        }
    }

    private func load() {
        task = appModel.fetchTask(id: taskID)
        if let task {
            appModel.selectSystem(task.systemId)
        }
    }

    private func delete() {
        guard let task else { return }
        let systemID = task.systemId
        appModel.deleteTask(id: task.id)
        if let itemId = task.itemId {
            appModel.navigateToItem(itemId)
        } else if let serviceId = task.serviceId {
            appModel.navigateToService(serviceId)
        } else {
            appModel.navigateToSystem(systemID)
        }
    }

    private func markComplete() {
        guard let task else { return }
        appModel.toggleTaskStatus(task)
        load()
    }

    @ViewBuilder
    private func header(for task: MaintenanceTask) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    let segments = breadcrumbSegments(for: task)
                    if !segments.isEmpty {
                        BreadcrumbBar(segments: segments)
                    }

                    Text(task.title)
                        .font(.title2).bold()
                        .strikethrough(isDone)
                        .foregroundStyle(isDone ? Theme.textMuted : Theme.textHeading)

                    if isDone {
                        Text("Completed")
                            .font(.caption)
                            .foregroundStyle(Theme.success)
                    } else if isOverdue {
                        Text("Overdue").badgeStyle(Theme.danger)
                    }
                }
                Spacer()
                Button("Edit") { isEditingTask = true }
                    .buttonStyle(.oldAppSecondary)
                Button("Delete") { isShowingDeleteConfirmation = true }
                    .buttonStyle(.oldAppGhostDanger)
            }
        }
        .padding(.top, 10)
        .padding(.bottom)
    }

    @ViewBuilder
    private func card(for task: MaintenanceTask) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if let notes = task.description, !notes.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Notes").font(.caption).foregroundStyle(Theme.textSecondary)
                    Text(notes).font(.callout).foregroundStyle(Theme.richText)
                }
            }

            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 16) {
                if let dueDateText = task.dueDateText(dateStyle: .abbreviated) {
                    metaField("Due Date", value: dueDateText, color: isOverdue ? Theme.danger : Theme.richText)
                }
                if let contractorName {
                    metaField("Contractor", value: contractorName, color: Theme.richText)
                }
                if !recurrenceDescription.isEmpty {
                    metaField("Repeats", value: recurrenceDescription, color: Theme.richText)
                }
                if let cost = task.cost {
                    metaField("Cost", value: cost.formatted(.currency(code: "USD")), color: Theme.success, weight: .semibold)
                }
            }

            if !isDone {
                Divider().overlay(Theme.borderSubtle)
                HStack {
                    Spacer()
                    Button("Mark complete", action: markComplete)
                        .buttonStyle(.oldAppPrimary)
                }
            }
        }
        .cardStyle()
    }

    private func metaField(_ label: String, value: String, color: Color, weight: Font.Weight = .regular) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
            Text(value).font(.subheadline.weight(weight)).foregroundStyle(color)
        }
    }
}
