import Foundation
import HomeLogCore

/// Cross-system aggregate data for DashboardView — ported from the old
/// Next.js app's `/api/dashboard` endpoint. Computed on demand (when the
/// Dashboard destination is selected), not kept continuously in sync with
/// every mutation elsewhere, matching how the old app only recomputed this
/// on page load rather than live.
struct DashboardData: Sendable {
    struct TaskEntry: Identifiable, Sendable {
        let task: MaintenanceTask
        let systemName: String
        let contextName: String?
        var id: String { task.id }
    }

    struct RecordEntry: Identifiable, Sendable {
        let record: ServiceRecord
        let systemName: String
        let contextName: String?
        var id: String { record.id }
    }

    struct SystemSummary: Identifiable, Sendable {
        let system: System
        let itemCount: Int
        let taskCount: Int
        let overdueCount: Int
        let serviceCount: Int
        var id: String { system.id }
    }

    /// One bar in the "Spending by Month" chart. Months with zero spending
    /// are simply absent (matches the reference's `GROUP BY month`, which
    /// only ever returns months that had at least one entry — not
    /// zero-filled), so this is not guaranteed to have one entry per month
    /// in the trailing 6-month window.
    struct MonthSpend: Identifiable, Sendable {
        let monthStart: Date
        let total: Double
        var id: Date { monthStart }
    }

    /// One row in the "Spending by System (This Year)" meter list.
    struct SystemSpend: Identifiable, Sendable {
        let systemID: String
        let systemName: String
        let total: Double
        var id: String { systemID }
    }

    var overdueTasks: [TaskEntry] = []
    var upcomingTasks: [TaskEntry] = []
    /// Recurring/reminder service records whose `next_due_date` has passed —
    /// the newest record per (item, service) that has a due date set, not
    /// every due record ever logged. See `AppModel.loadDashboard()`.
    var overdueRecords: [RecordEntry] = []
    var upcomingRecords: [RecordEntry] = []
    var recentRecords: [RecordEntry] = []
    var systemSummaries: [SystemSummary] = []
    var spentThisYear: Double = 0
    var spendByMonth: [MonthSpend] = []
    var spendBySystem: [SystemSpend] = []

    static let empty = DashboardData()
}
