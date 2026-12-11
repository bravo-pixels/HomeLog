import SwiftUI

/// Shared by DashboardView's "Systems Overview" (overdue badge, task count
/// colored red/amber by overdue status, counts are plain text — confirmed
/// from the reference's `app/(app)/dashboard/page.tsx`, no `Link` on any
/// count there) and SystemsPageView's grid (Edit button, no overdue badge,
/// item/service/task counts >0 are individually clickable deep links to
/// that tab — confirmed from `app/(app)/systems/page.tsx`, `?tab=items` etc,
/// with a working `hover:text-sky-400 underline`, unlike this app's broken
/// `hover:border-*` card hover). `onSelectCount` being non-nil is what
/// switches a card into the deep-linking variant; Dashboard doesn't pass it.
struct SystemSummaryCard: View {
    let summary: DashboardData.SystemSummary
    var showsOverdueBadge = true
    var onEdit: (() -> Void)?
    var onSelectCount: ((SystemDetailTab) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                SystemIconView(icon: summary.system.icon, font: .title3)
                Text(summary.system.name)
                    .font(.headline)
                    .foregroundStyle(Theme.textHeading)
                Spacer()
                if showsOverdueBadge, summary.overdueCount > 0 {
                    Text("\(summary.overdueCount) overdue")
                        .badgeStyle(Theme.danger)
                }
                if let onEdit {
                    Button("Edit", action: onEdit)
                        .buttonStyle(.oldAppEditPill)
                }
            }
            if let description = summary.system.description, !description.isEmpty {
                Text(description)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            // Deliberate deviation from the reference (which never shows the
            // longer-form `notes` field on a System card, only the short
            // `description`), requested directly: notes should be
            // glanceable from the tile, not just the edit form.
            if let notes = summary.system.notes?.strippingHTMLForPreview() {
                Text(notes)
                    .font(.caption)
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
            }
            counts
        }
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
        .hoverableCardStyle()
    }

    /// Matches the old app exactly: items and tasks always shown (even at
    /// zero), services only shown when there are any.
    private var counts: some View {
        HStack(spacing: 12) {
            countView(summary.itemCount, "item", tab: .items)
            if summary.serviceCount > 0 {
                countView(summary.serviceCount, "service", tab: .services)
            }
            countView(summary.taskCount, "task", tab: .tasks, colorByOverdue: showsOverdueBadge)
        }
        .font(.caption)
    }

    @ViewBuilder
    private func countView(_ count: Int, _ word: String, tab: SystemDetailTab, colorByOverdue: Bool = false) -> some View {
        let text = pluralized(count, word)
        let restingColor = colorByOverdue ? (summary.overdueCount > 0 ? Theme.danger : Theme.warning) : Theme.textMuted
        if count > 0, let onSelectCount {
            SystemCountLink(text: text, restingColor: restingColor) { onSelectCount(tab) }
        } else {
            Text(text).foregroundStyle(restingColor)
        }
    }

    private func pluralized(_ count: Int, _ word: String) -> String {
        "\(count) \(word)\(count == 1 ? "" : "s")"
    }
}

/// One per-count deep link (e.g. "2 tasks") on the Systems page grid —
/// `hover:text-sky-400 underline-offset-2 hover:underline` in the reference,
/// confirmed live as a working hover effect (unlike the card-level
/// `hover:border-*` bug documented in docs/archive/PLAN.md).
private struct SystemCountLink: View {
    let text: String
    let restingColor: Color
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text(text)
                .foregroundStyle(isHovering ? Theme.accent : restingColor)
                .underline(isHovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .pointerCursor()
    }
}
