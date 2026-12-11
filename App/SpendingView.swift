import SwiftUI
import HomeLogCore

/// Global Spending destination — ported from the old app's `/spending`
/// page: This-year/All-time stat cards, a type filter (All/Service
/// records/Tasks/Purchases), and the same three-way merged feed
/// (`AppModel.loadSpending()`) that backs Dashboard's "Spent this year"
/// stat. "+ Log expense" creates a `purchase`-type service record with no
/// item/service attachment — matches the reference's own Log-expense
/// modal (Amount/Description/System/Date/Contractor, no attach-to picker)
/// and reuses the same `RecordFormSheet(initialRecordType: "purchase")`
/// call already used by `QuickAddMenu`'s Spending quick-add.
struct SpendingView: View {
    @Environment(AppModel.self) private var appModel
    @State private var isLoggingExpense = false
    @State private var search = ""
    @State private var filter: Filter = .all

    private enum Filter: String, CaseIterable, Identifiable {
        case all, record, task, purchase
        var id: String { rawValue }
        var label: String {
            switch self {
            case .all: "All"
            case .record: "Service records"
            case .task: "Tasks"
            case .purchase: "Purchases"
            }
        }
    }

    private var filteredEntries: [SpendingEntry] {
        var entries = appModel.spendingSummary.entries
        switch filter {
        case .all: break
        case .record: entries = entries.filter { $0.type == .record }
        case .task: entries = entries.filter { $0.type == .task }
        case .purchase: entries = entries.filter { $0.type == .item || $0.type == .purchase }
        }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return entries }
        return entries.filter { entry in
            entry.title.lowercased().contains(query)
                || entry.systemName.lowercased().contains(query)
                || (entry.itemName ?? "").lowercased().contains(query)
                || (entry.contractorName ?? "").lowercased().contains(query)
        }
    }

    private var filteredTotal: Double {
        filteredEntries.reduce(0) { $0 + $1.cost }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacingSection) {
                HStack {
                    Text("Spending")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Theme.textHeading)
                    Spacer()
                    Button {
                        isLoggingExpense = true
                    } label: {
                        Label("Log Expense", systemImage: "plus")
                    }
                    .buttonStyle(.oldAppPrimary)
                }

                HStack(spacing: 12) {
                    statCard(title: "This Year", value: appModel.spendingSummary.totalYear, color: Theme.success)
                    statCard(title: "All Time", value: appModel.spendingSummary.totalAll, color: Theme.textMuted)
                }

                TextField("Search spending…", text: $search)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    HStack(spacing: 8) {
                        ForEach(Filter.allCases) { option in
                            Button(option.label) { filter = option }
                                .buttonStyle(.oldAppFilterChip(isSelected: filter == option))
                        }
                    }
                    Spacer()
                    if filter != .all || !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("\(filteredEntries.count) entries · \(filteredTotal, format: .currency(code: "USD"))")
                            .font(.caption)
                            .foregroundStyle(Theme.textMuted)
                    }
                }

                if filteredEntries.isEmpty {
                    CompactEmptyState("No spending entries found.")
                } else {
                    VStack(spacing: 8) {
                        ForEach(filteredEntries) { entry in
                            SpendingEntryRow(entry: entry)
                                .contentShape(Rectangle())
                                .onTapGesture { navigate(to: entry) }
                        }
                    }
                }
            }
            .pageContentWidth()
            .padding(Theme.spacingModal)
        }
        .background(Theme.background)
        .onAppear { appModel.loadSpending() }
        .sheet(isPresented: $isLoggingExpense, onDismiss: { appModel.loadSpending() }) {
            RecordFormSheet(existing: nil, requiresSystemPicker: true, initialRecordType: "purchase")
        }
    }

    private func navigate(to entry: SpendingEntry) {
        switch entry.type {
        case .record, .purchase:
            appModel.navigateToRecord(entry.rawID)
        case .task:
            appModel.navigateToTask(entry.rawID)
        case .item:
            if let itemID = entry.itemID { appModel.navigateToItem(itemID) }
        }
    }

    private func statCard(title: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value, format: .currency(code: "USD"))
                .font(.title2.weight(.bold))
                .foregroundStyle(color)
            Text(title.uppercased())
                .font(.caption)
                .foregroundStyle(Theme.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cornerRadiusCard))
        .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadiusCard).stroke(Theme.border, lineWidth: 1))
    }
}

private struct SpendingEntryRow: View {
    let entry: SpendingEntry

    @Environment(AppModel.self) private var appModel
    @State private var isHoveringSystem = false

    private var typeLabel: String {
        switch entry.type {
        case .record: "Service Record"
        case .task: "Task"
        case .item, .purchase: "Purchase"
        }
    }

    private var typeColor: Color {
        switch entry.type {
        case .record: Theme.accent
        case .task: Theme.warning
        case .item, .purchase: Theme.purple
        }
    }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(entry.title).font(.headline).foregroundStyle(Theme.textHeading)
                    Text(typeLabel).badgeStyle(typeColor)
                }
                HStack(spacing: 4) {
                    Button {
                        appModel.navigateToSystem(entry.systemID)
                    } label: {
                        Text(entry.systemName)
                            .foregroundStyle(isHoveringSystem ? Theme.textSecondary : Theme.textMuted)
                    }
                    .buttonStyle(.plain)
                    .onHover { isHoveringSystem = $0 }
                    .pointerCursor()
                    if let itemName = entry.itemName, entry.type != .item {
                        Text("›")
                        Text(itemName)
                    }
                    if let contractorName = entry.contractorName {
                        Text("·")
                        Text(contractorName)
                    }
                }
                .font(.caption)
                .foregroundStyle(Theme.textMuted)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(entry.cost, format: .currency(code: "USD"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.success)
                Text(entry.date, style: .date)
                    .font(.caption)
                    .foregroundStyle(Theme.textMuted)
            }
        }
        .hoverableCardStyle()
    }
}
