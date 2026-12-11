import SwiftUI
import HomeLogCore

/// Persistent "Search everything…" bar shown above every page's content,
/// ported from the old app's `GlobalSearch` component. Debounce is skipped
/// (SQLite reads here are effectively instant, unlike the old app's network
/// round-trip) — searches on every keystroke past 2 characters.
struct GlobalSearchBar: View {
    @Environment(AppModel.self) private var appModel
    @FocusState private var isFocused: Bool

    var body: some View {
        @Bindable var appModel = appModel
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Theme.textMuted)
                TextField("Search everything…", text: $appModel.searchQuery)
                    .textFieldStyle(.plain)
                    .focused($isFocused)
                    .onChange(of: appModel.searchQuery) { appModel.performSearch() }
                if !appModel.searchQuery.isEmpty {
                    Button {
                        appModel.clearSearch()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.textMuted)
                    .pointerCursor()
                }
            }
            .padding(10)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cornerRadiusButton))
            .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadiusButton).stroke(Theme.border, lineWidth: 1))
        }
        .overlay(alignment: .top) {
            let trimmedQuery = appModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            if isFocused && trimmedQuery.count >= 2 {
                SearchResultsDropdown(
                    query: trimmedQuery, results: appModel.searchResults, onSelect: select, onSelectItem: selectItem,
                    onSelectTask: selectTask, onSelectService: selectService, onSelectRecord: selectRecord
                )
                .offset(y: 46)
            }
        }
        .zIndex(100)
    }

    private func select(destination: AppDestination, systemID: System.ID?) {
        if let systemID {
            appModel.navigateToSystem(systemID)
        } else {
            appModel.selectedDestination = destination
        }
        appModel.clearSearch()
        isFocused = false
    }

    /// Items navigate straight to their own detail page — matching the old
    /// app's search, which links items to `/items/[id]` directly.
    private func selectItem(_ id: Item.ID) {
        appModel.navigateToItem(id)
        appModel.clearSearch()
        isFocused = false
    }

    private func selectService(_ id: Service.ID) {
        appModel.navigateToService(id)
        appModel.clearSearch()
        isFocused = false
    }

    private func selectRecord(_ id: ServiceRecord.ID) {
        appModel.navigateToRecord(id)
        appModel.clearSearch()
        isFocused = false
    }

    /// Reference's search dropdown does NOT link tasks to their own detail
    /// page — it links to the task's item, else service, else system, same
    /// priority already used by `TasksView`'s breadcrumb and every other
    /// task-attachment resolution in this app (confirmed from
    /// `components/GlobalSearch.tsx`, not a guess).
    private func selectTask(_ task: MaintenanceTask) {
        if let itemId = task.itemId {
            appModel.navigateToItem(itemId)
        } else if let serviceId = task.serviceId {
            appModel.navigateToService(serviceId)
        } else {
            appModel.navigateToSystem(task.systemId)
        }
        appModel.clearSearch()
        isFocused = false
    }
}

private struct SearchResultsDropdown: View {
    let query: String
    let results: SearchResults
    let onSelect: (AppDestination, System.ID?) -> Void
    let onSelectItem: (Item.ID) -> Void
    let onSelectTask: (MaintenanceTask) -> Void
    let onSelectService: (Service.ID) -> Void
    let onSelectRecord: (ServiceRecord.ID) -> Void

    private var content: some View {
        Group {
            if results.isEmpty {
                Text("No results for “\(query)”")
                    .font(.callout)
                    .foregroundStyle(Theme.textMuted)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    group("Systems", results.systems) { system in
                        row(title: system.name, subtitle: system.description) {
                            onSelect(.systems, system.id)
                        }
                    }
                    group("Tasks", results.tasks) { entry in
                        row(title: entry.task.title, subtitle: taskSubtitle(entry)) {
                            onSelectTask(entry.task)
                        }
                    }
                    group("Items", results.items) { entry in
                        row(title: entry.item.name, subtitle: itemSubtitle(entry)) {
                            onSelectItem(entry.item.id)
                        }
                    }
                    group("Services", results.services) { entry in
                        row(title: entry.service.name, subtitle: serviceSubtitle(entry)) {
                            onSelectService(entry.service.id)
                        }
                    }
                    group("Records", results.records) { entry in
                        row(title: entry.record.title, subtitle: recordSubtitle(entry)) {
                            onSelectRecord(entry.record.id)
                        }
                    }
                    group("Contractors", results.contractors) { contractor in
                        row(title: contractor.displayName, subtitle: contractorSubtitle(contractor)) {
                            onSelect(.contractors, nil)
                        }
                    }
                }
                .padding(8)
            }
        }
    }

    var body: some View {
        // Plain content, no ScrollView: a ScrollView here proved unreliable
        // at sizing itself to dynamic content inside this view's
        // .overlay(alignment: .top) context — confirmed via the
        // accessibility tree, not just visually. With `.frame(maxHeight:
        // 320)` alone, the dropdown's actual laid-out frame was stuck at
        // 420×36 (about one row) no matter how many groups/rows matched.
        // Several targeted fixes (raising this view's zIndex, safeAreaInset
        // instead of a VStack sibling, forcing a fresh view identity per
        // query, GeometryReader-measuring true content height into an
        // explicit frame) were each tried and either did nothing or traded
        // the original bug for a new one (content overflowing the card's
        // background, or the dropdown not appearing at all). Results are
        // already capped at 5 per category server-side, so uncapped natural
        // height stays bounded in practice — simpler and reliable beats
        // matching the reference's internal max-height-with-scroll exactly.
        content
            .frame(maxWidth: 420)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cornerRadiusCard))
            .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadiusCard).stroke(Theme.border, lineWidth: 1))
            .shadow(color: .black.opacity(0.3), radius: 12, y: 4)
    }

    private func taskSubtitle(_ entry: TaskSearchEntry) -> String {
        var text = entry.systemName
        if let itemName = entry.itemName { text += " › \(itemName)" }
        if let dueDateText = entry.task.dueDateText(dateStyle: .abbreviated) {
            text += " · \(dueDateText)"
        }
        return text
    }

    private func itemSubtitle(_ entry: ItemSearchEntry) -> String {
        var text = entry.systemName
        if let make = entry.item.make, !make.isEmpty { text += " · \(make)" }
        if let model = entry.item.model, !model.isEmpty { text += " \(model)" }
        return text
    }

    private func serviceSubtitle(_ entry: ServiceSearchEntry) -> String {
        var text = entry.systemName
        if let description = entry.service.description, !description.isEmpty { text += " · \(description)" }
        return text
    }

    private func recordSubtitle(_ entry: RecordSearchEntry) -> String {
        var text = entry.systemName
        if let contextName = entry.contextName { text += " › \(contextName)" }
        if let datePerformed = Recurrence.parseDueDate(entry.record.datePerformed) {
            text += " · \(datePerformed.formatted(date: .abbreviated, time: .omitted))"
        }
        return text
    }

    private func contractorSubtitle(_ contractor: Contractor) -> String {
        [contractor.company, contractor.specialty].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    @ViewBuilder
    private func group<T: Identifiable>(
        _ title: String, _ entries: [T], @ViewBuilder rowContent: @escaping (T) -> some View
    ) -> some View {
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).sectionTitleStyle().padding(.horizontal, 6)
                ForEach(entries) { entry in
                    rowContent(entry)
                }
            }
        }
    }

    private func row(title: String, subtitle: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).foregroundStyle(Theme.textPrimary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .pointerCursor()
    }
}
