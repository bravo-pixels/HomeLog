import SwiftUI
import HomeLogCore

/// Cross-system home base, ported from the old Next.js app's `/dashboard`.
///
/// Phase 3: the Overdue/Due-in-30-days/Recent-records stat tiles are no
/// longer plain number+label cards — each embeds its own item list (task
/// rows with checkbox + due date, or a 2-item record preview), replacing
/// what used to be separate full-width sections below the tile row. This
/// is a deliberate deviation from the reference (whose stat cards are just
/// `<Link>`s with a count), requested directly rather than ported. The
/// spending-trend cards (`SpendingByMonthCard`/`SpendingBySystemCard`) are
/// hand-rolled SwiftUI shapes rather than Swift Charts, chosen for exact
/// visual parity with the reference's custom CSS bars/meters.
struct DashboardView: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacingPageHeader) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Dashboard")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Theme.textHeading)
                    Spacer()
                    Text(Date(), style: .date)
                        .foregroundStyle(Theme.textSecondary)
                }

                QuickAddMenu()

                statTiles

                if appModel.dashboardData.overdueTasks.isEmpty && appModel.dashboardData.upcomingTasks.isEmpty
                    && appModel.dashboardData.overdueRecords.isEmpty && appModel.dashboardData.upcomingRecords.isEmpty {
                    ContentUnavailableView(
                        "All Caught Up", systemImage: "checkmark.circle",
                        description: Text("No overdue or upcoming tasks.")
                    )
                }

                // Reference only renders this section at all when there's at
                // least one system (`data.systems.length > 0`) — confirmed
                // against app/(app)/dashboard/page.tsx, not assumed.
                if !appModel.dashboardData.systemSummaries.isEmpty {
                    section(
                        title: "Systems Overview", trailingLinkTitle: "View all →",
                        onTrailingLinkTap: { appModel.selectedDestination = .systems }
                    ) {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                            ForEach(appModel.dashboardData.systemSummaries) { summary in
                                Button {
                                    appModel.navigateToSystem(summary.system.id)
                                } label: {
                                    SystemSummaryCard(summary: summary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                // Reference only renders this grid when at least one of the
                // two charts has data (`data.spendByMonth.length > 0 ||
                // data.spendBySystem.length > 0`), and positions it between
                // Systems Overview and Recent Records — confirmed live
                // against the reference's own /dashboard, not inferred from
                // source alone.
                if !appModel.dashboardData.spendByMonth.isEmpty || !appModel.dashboardData.spendBySystem.isEmpty {
                    // LazyVGrid vertically centers cells of unequal height
                    // within a row by default — pin each card to the top of
                    // its cell instead, matching the reference's CSS grid
                    // (items start-aligned, not centered).
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        if !appModel.dashboardData.spendByMonth.isEmpty {
                            SpendingByMonthCard(months: appModel.dashboardData.spendByMonth) {
                                appModel.selectedDestination = .spending
                            }
                            .frame(maxHeight: .infinity, alignment: .top)
                        }
                        if !appModel.dashboardData.spendBySystem.isEmpty {
                            SpendingBySystemCard(systems: appModel.dashboardData.spendBySystem)
                                .frame(maxHeight: .infinity, alignment: .top)
                        }
                    }
                }

                if !appModel.dashboardData.recentRecords.isEmpty {
                    section(
                        title: "Recent Records", trailingLinkTitle: "View all →",
                        onTrailingLinkTap: { appModel.selectedDestination = .records }
                    ) {
                        ForEach(appModel.dashboardData.recentRecords) { entry in
                            Button {
                                appModel.navigateToRecord(entry.record.id)
                            } label: {
                                RecordEntryRow(entry: entry)
                            }
                            .buttonStyle(.plain)
                            .pointerCursor()
                        }
                    }
                }
            }
            .pageContentWidth()
            .padding(Theme.spacingModal)
        }
        .background(Theme.background)
        .onAppear { appModel.loadDashboard() }
    }

    /// Each tile is its own clickable card (Overdue/Due-in-30-days →
    /// `/tasks`, Recent Records → `/records`, Spent This Year → `/spending`,
    /// confirmed live against the reference). Overdue/Due-in-30-days/Recent
    /// Records now also embed their own item list beneath the count, so the
    /// row is `.top`-aligned rather than letting SwiftUI center tiles of
    /// different heights against each other.
    private var statTiles: some View {
        HStack(alignment: .top, spacing: 12) {
            StatCard(
                value: "\(overdueEntries.count)", label: "OVERDUE",
                color: overdueEntries.isEmpty ? Theme.success : Theme.danger,
                onHeaderTap: {
                    appModel.pendingTasksFilter = .overdue
                    appModel.selectedDestination = .tasks
                }
            ) {
                if !overdueEntries.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(overdueEntries) { entry in
                            switch entry {
                            case .task(let taskEntry):
                                CompactTaskRow(entry: taskEntry, badgeColor: Theme.danger, isOverdue: true) {
                                    appModel.toggleTaskStatus(taskEntry.task)
                                    appModel.loadDashboard()
                                }
                            case .record(let recordEntry):
                                CompactRecordDueRow(entry: recordEntry, badgeColor: Theme.danger)
                            }
                        }
                    }
                }
            }

            StatCard(
                value: "\(upcomingEntries.count)", label: "DUE IN 30 DAYS",
                color: Theme.warning,
                onHeaderTap: {
                    appModel.pendingTasksFilter = .upcoming
                    appModel.selectedDestination = .tasks
                }
            ) {
                if !upcomingEntries.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(upcomingEntries) { entry in
                            switch entry {
                            case .task(let taskEntry):
                                CompactTaskRow(entry: taskEntry, badgeColor: Theme.warning, isOverdue: false) {
                                    appModel.toggleTaskStatus(taskEntry.task)
                                    appModel.loadDashboard()
                                }
                            case .record(let recordEntry):
                                CompactRecordDueRow(entry: recordEntry, badgeColor: Theme.warning)
                            }
                        }
                    }
                }
            }

            StatCard(
                // Count reflects what's actually listed in this tile (capped
                // at 2 per phase 3 markup), not the full recentRecords total
                // — that fuller count still drives the "Recent Records"
                // section further down the page.
                value: "\(min(appModel.dashboardData.recentRecords.count, 2))", label: "RECENT RECORDS",
                color: Theme.accent,
                onHeaderTap: { appModel.selectedDestination = .records }
            ) {
                if !appModel.dashboardData.recentRecords.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(appModel.dashboardData.recentRecords.prefix(2)) { entry in
                            CompactRecordRow(entry: entry)
                        }
                    }
                }
            }

            StatCard(
                value: appModel.dashboardData.spentThisYear.formatted(.currency(code: "USD").precision(.fractionLength(0))),
                label: "SPENT THIS YEAR",
                color: Theme.success,
                onHeaderTap: { appModel.selectedDestination = .spending }
            ) {
                EmptyView()
            }
        }
    }

    private var overdueEntries: [DueTileEntry] {
        (appModel.dashboardData.overdueTasks.map(DueTileEntry.task) + appModel.dashboardData.overdueRecords.map(DueTileEntry.record))
            .sorted { $0.dueDateString < $1.dueDateString }
    }

    private var upcomingEntries: [DueTileEntry] {
        (appModel.dashboardData.upcomingTasks.map(DueTileEntry.task) + appModel.dashboardData.upcomingRecords.map(DueTileEntry.record))
            .sorted { $0.dueDateString < $1.dueDateString }
    }

    /// Matches the reference's `.section-title`: always the same muted-gray,
    /// uppercase text regardless of section (confirmed live — "Overdue" and
    /// "Due in 30 days" are not colored red/amber there despite their badges
    /// being colored). The reference conveys urgency via a literal colored
    /// emoji glyph prefixed to the title text; an SF Symbol icon colored
    /// independently of the (always-muted) text is the native equivalent.
    /// "Systems overview" and "Recent service records" have no icon at all
    /// in the reference, so `systemImage` is optional here. `trailingLinkTitle`
    /// matches the reference's "View all →" links, now wired to
    /// `onTrailingLinkTap` — both current call sites' destinations
    /// (`/systems`, `/records`) exist now, so these are no longer static.
    private func section(
        title: String, systemImage: String? = nil, iconColor: Color = Theme.textMuted,
        trailingLinkTitle: String? = nil, onTrailingLinkTap: (() -> Void)? = nil,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: Theme.spacingSection) {
            HStack {
                HStack(spacing: 6) {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .foregroundStyle(iconColor)
                    }
                    Text(title).sectionTitleStyle()
                }
                Spacer()
                if let trailingLinkTitle {
                    if let onTrailingLinkTap {
                        Button(trailingLinkTitle, action: onTrailingLinkTap)
                            .buttonStyle(.plain)
                            .font(.caption)
                            .foregroundStyle(Theme.accent)
                            .pointerCursor()
                    } else {
                        Text(trailingLinkTitle)
                            .font(.caption)
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
            content()
        }
    }
}

/// A stat tile that's also a mini list container. The value/label header is
/// its own clickable region (navigates to the full list); `listContent` is
/// rendered beneath it when non-empty, letting the tile grow taller than its
/// siblings — the row wrapping these is `.top`-aligned to accommodate that.
private struct StatCard<ListContent: View>: View {
    let value: String
    let label: String
    let color: Color
    let onHeaderTap: () -> Void
    @ViewBuilder let listContent: () -> ListContent

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onHeaderTap) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(value)
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(label)
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .pointerCursor()

            listContent()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.spacingStatCard)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cornerRadiusCard))
        .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadiusCard).stroke(Theme.border, lineWidth: 1))
    }
}

/// Merges tasks and due service records into one date-sorted list for the
/// Overdue/Due-in-30-days tiles, so a recurring service due date and a task
/// due date compete for the same "most urgent first" ordering rather than
/// being shown as two disconnected lists.
private enum DueTileEntry: Identifiable {
    case task(DashboardData.TaskEntry)
    case record(DashboardData.RecordEntry)

    var id: String {
        switch self {
        case .task(let entry): "task-\(entry.id)"
        case .record(let entry): "record-\(entry.id)"
        }
    }

    var dueDateString: String {
        switch self {
        case .task(let entry): entry.task.dueDate ?? ""
        case .record(let entry): entry.record.nextDueDate ?? ""
        }
    }
}

/// Condensed task row for inside a stat tile — checkbox, title, due date
/// badge, no breadcrumb (the tile is too narrow to fit it legibly).
private struct CompactTaskRow: View {
    @Environment(AppModel.self) private var appModel
    let entry: DashboardData.TaskEntry
    let badgeColor: Color
    let isOverdue: Bool
    let onToggle: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            TaskCheckbox(isDone: false, isOverdue: isOverdue, action: onToggle)

            Button {
                appModel.navigateToTask(entry.task.id)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.task.title)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textHeading)
                        .lineLimit(1)
                    if let dueDateText = entry.task.dueDateText(dateStyle: .long) {
                        Text(dueDateText)
                            .badgeStyle(badgeColor)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .pointerCursor()
        }
    }
}

/// Condensed row for a recurring/reminder service record inside the
/// Overdue/Due-in-30-days tiles — same layout as `CompactTaskRow`, but no
/// checkbox (records have no status/complete action; logging the next
/// service record is what "completes" the due date) and the repeat icon
/// `RecordEntryRow` already uses elsewhere, in the same 20pt slot the
/// checkbox occupies, so the two row kinds still align in a merged list.
private struct CompactRecordDueRow: View {
    @Environment(AppModel.self) private var appModel
    let entry: DashboardData.RecordEntry
    let badgeColor: Color

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.textMuted)
                .frame(width: 20, height: 20)

            Button {
                appModel.navigateToRecord(entry.record.id)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.record.title)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textHeading)
                        .lineLimit(1)
                    if let dueDate = entry.record.nextDueDate.flatMap({ Recurrence.parseDueDate($0) }) {
                        Text(dueDate, style: .date)
                            .badgeStyle(badgeColor)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .pointerCursor()
        }
    }
}

/// Condensed record row for inside the Recent Records stat tile — title and
/// cost only, no breadcrumb, matching `CompactTaskRow`'s space constraints.
private struct CompactRecordRow: View {
    @Environment(AppModel.self) private var appModel
    let entry: DashboardData.RecordEntry

    var body: some View {
        Button {
            appModel.navigateToRecord(entry.record.id)
        } label: {
            HStack(spacing: 8) {
                Text(entry.record.title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.textHeading)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let cost = entry.record.cost {
                    Text(cost, format: .currency(code: "USD"))
                        .font(.caption2)
                        .foregroundStyle(Theme.richText)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor()
    }
}

private struct RecordEntryRow: View {
    let entry: DashboardData.RecordEntry

    private var breadcrumb: String {
        [entry.systemName, entry.contextName].compactMap { $0 }.joined(separator: " › ")
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.record.title).font(.headline).foregroundStyle(Theme.textHeading)
                Text(breadcrumb).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            // Reference: record cost is plain slate-300 (Theme.richText)
            // here, not the green used for Task costs — confirmed from
            // source (`text-sm font-medium text-slate-300`), not a guess.
            if let cost = entry.record.cost {
                Text(cost, format: .currency(code: "USD"))
                    .foregroundStyle(Theme.richText)
            }
        }
        .cardStyle()
    }
}

/// "Spending by Month" card — trailing 6 months (whichever had spending;
/// empty months are simply absent, not zero-filled, matching the
/// reference's `GROUP BY month`). Bars are scaled to an 80pt cap exactly
/// like the reference's `Math.max((total/max) * 80, total > 0 ? 4 : 0)`.
private struct SpendingByMonthCard: View {
    let months: [DashboardData.MonthSpend]
    let onTap: () -> Void

    private var maxTotal: Double { max(months.map(\.total).max() ?? 1, 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Spending by Month").sectionTitleStyle()
                Spacer()
                Button("View all →", action: onTap)
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(Theme.accent)
                    .pointerCursor()
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(months) { month in
                    MonthBar(month: month, maxTotal: maxTotal, onTap: onTap)
                }
            }
        }
        .cardStyle()
    }
}

private struct MonthBar: View {
    let month: DashboardData.MonthSpend
    let maxTotal: Double
    let onTap: () -> Void
    @State private var isHovering = false

    private var barHeight: CGFloat {
        guard month.total > 0 else { return 0 }
        return max(CGFloat(month.total / maxTotal) * 80, 4)
    }

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 4) {
                Text(month.total > 0 ? month.total.formatted(.currency(code: "USD").precision(.fractionLength(0))) : "")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
                    .fill(LinearGradient(colors: [Theme.accent, Theme.accentDim], startPoint: .top, endPoint: .bottom))
                    .frame(height: barHeight)
                    .frame(maxWidth: .infinity)
                Text(month.monthStart, format: .dateTime.month(.abbreviated))
                    .font(.caption2)
                    .foregroundStyle(Theme.textMuted)
            }
            .frame(maxWidth: .infinity)
            .opacity(isHovering ? 0.8 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .pointerCursor()
    }
}

/// "Spending by System (This Year)" card — horizontal meter per system,
/// capped at the top 6 by total. No "View all" link, matching the
/// reference (only the Month card has one).
private struct SpendingBySystemCard: View {
    let systems: [DashboardData.SystemSpend]

    private var maxTotal: Double { max(systems.map(\.total).max() ?? 1, 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Spending by System (This Year)").sectionTitleStyle()
            VStack(alignment: .leading, spacing: 10) {
                ForEach(systems) { system in
                    SystemSpendRow(system: system, maxTotal: maxTotal)
                }
            }
        }
        .cardStyle()
    }
}

private struct SystemSpendRow: View {
    @Environment(AppModel.self) private var appModel
    let system: DashboardData.SystemSpend
    let maxTotal: Double
    @State private var isHovering = false

    var body: some View {
        Button {
            appModel.navigateToSystem(system.systemID)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(system.systemName).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(system.total, format: .currency(code: "USD").precision(.fractionLength(0)))
                }
                .font(.caption)
                .foregroundStyle(isHovering ? Theme.textHeading : Theme.textSecondary)

                // Reference's track is literally the same `#1e293b` as the
                // card background (confirmed against `.card` in
                // globals.css) — effectively invisible except for the
                // filled portion, so `Theme.surface` (the card's own fill)
                // is correct here, not a visible border/track color.
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.surface)
                        Capsule()
                            .fill(LinearGradient(colors: [Theme.accent, Theme.accentDim], startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width * CGFloat(system.total / maxTotal))
                            .opacity(isHovering ? 0.8 : 1)
                    }
                }
                .frame(height: 8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .pointerCursor()
    }
}
