import SwiftUI
import HomeLogCore

/// Pushed onto the shared Systems navigation stack — ported from the old
/// app's `/services/[id]`: header (back-to-system, name/description,
/// compact Delete — same compact button treatment as Item detail, confirmed
/// live against the reference, unlike Task/Record detail's full-size
/// buttons), a compact Edit button row, a Meta card (Contractor/Notes, each
/// shown only when present), an Attachments card (`AttachmentsCard`, shared
/// with Item/Task/Record detail), and an underlined Tasks/Records tab bar.
///
/// Both Tasks- and Records-tab rows link to their own detail pages
/// (`TaskDetailPageView`/`RecordDetailPageView`), matching the reference
/// exactly.
struct ServiceDetailPageView: View {
    let serviceID: String

    @Environment(AppModel.self) private var appModel
    @State private var service: Service?
    @State private var selectedTab: Tab = .tasks
    @State private var isEditingService = false
    @State private var isShowingDeleteConfirmation = false
    @State private var isAddingTask = false
    @State private var isAddingRecord = false

    private enum Tab {
        case tasks, records
    }

    private var systemName: String? {
        service.flatMap { s in appModel.allSystems.first(where: { $0.id == s.systemId })?.name }
    }

    private var contractorName: String? {
        guard let id = service?.contractorId else { return nil }
        return appModel.contractors.first { $0.id == id }?.displayName
    }

    private var tasksForService: [MaintenanceTask] {
        guard let service else { return [] }
        return appModel.tasks
            .filter { $0.serviceId == service.id && $0.status != "done" }
            .sorted { ($0.dueDate ?? "9999") < ($1.dueDate ?? "9999") }
    }

    private var recordsForService: [ServiceRecord] {
        guard let service else { return [] }
        return appModel.serviceRecords
            .filter { $0.serviceId == service.id }
            .sorted { $0.datePerformed > $1.datePerformed }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GlobalSearchBar()
                .padding(.horizontal)
                .padding(.top)
            if let service {
                header(for: service)
                metaCard(for: service)
                AttachmentsCard(serviceId: service.id)
                    .padding(.horizontal)
                    .padding(.bottom, 12)

                HStack(spacing: 20) {
                    TabBarButton(title: "Tasks (\(tasksForService.count))", isSelected: selectedTab == .tasks) {
                        selectedTab = .tasks
                    }
                    TabBarButton(title: "Records (\(recordsForService.count))", isSelected: selectedTab == .records) {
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
        // `service` is a one-time local snapshot (`load()`), not a live
        // binding into `appModel` — same stale-snapshot bug as
        // RecordDetailView/ItemDetailView, fixed the same way.
        .sheet(isPresented: $isEditingService, onDismiss: load) {
            if let service { ServiceFormSheet(existing: service) }
        }
        .sheet(isPresented: $isAddingTask) {
            TaskFormSheet(existing: nil, presetServiceID: serviceID)
        }
        .sheet(isPresented: $isAddingRecord) {
            RecordFormSheet(existing: nil, presetServiceID: serviceID)
        }
        .confirmationDialog(
            "Delete \(service?.name ?? "")?",
            isPresented: $isShowingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive, action: delete)
        }
    }

    private func load() {
        service = appModel.fetchService(id: serviceID)
        if let service {
            appModel.selectSystem(service.systemId)
        }
    }

    private func delete() {
        guard let service else { return }
        let systemID = service.systemId
        appModel.deleteService(id: service.id)
        appModel.navigateToSystem(systemID)
    }

    @ViewBuilder
    private func header(for service: Service) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        appModel.navigateToSystem(service.systemId)
                    } label: {
                        Label(systemName ?? "System", systemImage: "chevron.left")
                            .font(.caption)
                            .foregroundStyle(Theme.textMuted)
                    }
                    .buttonStyle(.plain)
                    .pointerCursor()
                    .padding(.bottom, 10)

                    Text(service.name)
                        .font(.title2).bold()
                        .foregroundStyle(Theme.textHeading)

                    if let description = service.description, !description.isEmpty {
                        Text(description).font(.subheadline).foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer()
                Button("Delete") { isShowingDeleteConfirmation = true }
                    .buttonStyle(.oldAppGhostDanger.compact())
            }
            HStack {
                Spacer()
                Button("Edit service details") { isEditingService = true }
                    .buttonStyle(.oldAppSecondary.compact())
            }
        }
        .padding()
    }

    @ViewBuilder
    private func metaCard(for service: Service) -> some View {
        let hasNotes = (service.notes?.isEmpty == false)
        if contractorName != nil || hasNotes {
            VStack(alignment: .leading, spacing: 12) {
                if let contractorName {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Contractor").font(.caption).foregroundStyle(Theme.textSecondary)
                        Text(contractorName).font(.subheadline).foregroundStyle(Theme.richText)
                    }
                }
                if let notes = service.notes, !notes.isEmpty {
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
            if tasksForService.isEmpty {
                CompactEmptyState("No upcoming tasks.")
            } else {
                VStack(spacing: 8) {
                    ForEach(tasksForService) { task in
                        ServiceTaskRow(task: task)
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
            if recordsForService.isEmpty {
                CompactEmptyState("No service records yet.")
            } else {
                VStack(spacing: 8) {
                    ForEach(recordsForService) { record in
                        ServiceRecordRow(record: record)
                            .contentShape(Rectangle())
                            .onTapGesture { appModel.navigateToRecord(record.id) }
                    }
                }
            }
        }
    }
}

/// Mirrors `ItemDetailView`'s `ItemTaskRow` exactly — same 3-state due-date
/// text color, same checkbox, same title-link-to-`TaskDetailPageView`.
private struct ServiceTaskRow: View {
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

/// Mirrors `ItemDetailView`'s `ItemRecordRow` exactly — full-card link to
/// `RecordDetailPageView`, matching the reference's `services/[id]` Records
/// tab (`<Link href="/records/[id]">`).
private struct ServiceRecordRow: View {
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
            if let cost = record.cost {
                Text(cost, format: .currency(code: "USD"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.richText)
            }
        }
        .hoverableCardStyle()
    }
}
