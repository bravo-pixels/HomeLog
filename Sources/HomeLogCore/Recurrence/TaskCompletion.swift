import Foundation
import GRDB

/// Completing and un-completing tasks, including recurring roll-forward.
///
/// `complete` ports the reference's `PATCH /api/tasks/[id]`: mark the task
/// done, and if it repeats, insert the next occurrence (unless its end
/// condition has been reached).
///
/// `uncomplete` has no reference equivalent — the web app's done checkmark
/// isn't clickable. Here, unchecking a done task undoes the completion: the
/// task goes back to upcoming, and the occurrence that completion created is
/// removed, as long as it hasn't been touched since.
public enum TaskCompletion {
    /// The task that completing `task` would create, not yet inserted — or
    /// nil if `task` doesn't repeat, has no due date, or has reached its end
    /// condition. Mirrors the reference's `if (t.repeat_interval && t.due_date)`
    /// branch, including keeping a time-of-day component only if the current
    /// due date had one.
    public static func nextOccurrence(
        of task: MaintenanceTask, createdAt: String = DatabaseDate.now, calendar: Calendar = .current
    ) -> MaintenanceTask? {
        guard let interval = task.repeatInterval, !interval.isEmpty,
              let currentDueString = task.dueDate, !currentDueString.isEmpty,
              let currentDue = Recurrence.parseDueDate(currentDueString, calendar: calendar)
        else { return nil }

        let nextDue = Recurrence.getNextOccurrence(currentDue, interval: interval, calendar: calendar)
        guard Recurrence.shouldCreateNextOccurrence(task.repeatEnd, nextDue: nextDue, calendar: calendar) else { return nil }

        let nextDueString = Recurrence.dueDateHasTime(currentDueString)
            ? Recurrence.toDateTimeString(nextDue, calendar: calendar)
            : Recurrence.toDateOnlyString(nextDue, calendar: calendar)

        return MaintenanceTask(
            title: task.title,
            description: task.description,
            dueDate: nextDueString,
            repeatInterval: interval,
            repeatAnchor: task.repeatAnchor,
            repeatEnd: Recurrence.advanceRepeatEnd(task.repeatEnd),
            status: "upcoming",
            cost: task.cost,
            contractorId: task.contractorId,
            systemId: task.systemId,
            itemId: task.itemId,
            serviceId: task.serviceId,
            reminderSent: false,
            createdAt: createdAt,
            updatedAt: createdAt
        )
    }

    /// Marks the task done and inserts its next occurrence, if any. Returns
    /// the inserted occurrence. A no-op for a task that's already done, so a
    /// double click can't create two next occurrences.
    ///
    /// The completed task's `updated_at` and the new occurrence's
    /// `created_at`/`updated_at` share one timestamp — `uncomplete` relies on
    /// that to find the occurrence this completion created.
    @discardableResult
    public static func complete(
        taskID: MaintenanceTask.ID, in db: Database, now: String = DatabaseDate.now, calendar: Calendar = .current
    ) throws -> MaintenanceTask? {
        guard var task = try MaintenanceTask.fetchOne(db, key: taskID), task.status != "done" else { return nil }
        task.status = "done"
        task.updatedAt = now
        try task.update(db)

        guard let next = nextOccurrence(of: task, createdAt: now, calendar: calendar) else { return nil }
        try next.insert(db)
        return next
    }

    /// Sets a done task back to upcoming and deletes the occurrence its
    /// completion created. Returns that deleted occurrence, if there was one.
    ///
    /// The occurrence is only deleted if it's untouched: still upcoming,
    /// never edited (`created_at == updated_at`, both equal to the completed
    /// task's `updated_at`), still carrying the computed due date, and with
    /// no attachments. If the user has already edited, completed, or
    /// attached a file to it, it's kept — deleting it would throw away their
    /// changes — and only the status of this task is reverted.
    @discardableResult
    public static func uncomplete(
        taskID: MaintenanceTask.ID, in db: Database, now: String = DatabaseDate.now, calendar: Calendar = .current
    ) throws -> MaintenanceTask? {
        guard var task = try MaintenanceTask.fetchOne(db, key: taskID), task.status == "done" else { return nil }
        let completedAt = task.updatedAt

        var spawned: MaintenanceTask?
        if let expected = nextOccurrence(of: task, createdAt: completedAt, calendar: calendar) {
            spawned = try MaintenanceTask.fetchOne(db, sql: """
                SELECT * FROM tasks
                WHERE status = 'upcoming'
                  AND system_id = ? AND title = ? AND due_date = ?
                  AND created_at = ? AND updated_at = ?
                  AND id != ?
                  AND NOT EXISTS (SELECT 1 FROM attachments WHERE attachments.task_id = tasks.id)
                LIMIT 1
                """, arguments: [
                    expected.systemId, expected.title, expected.dueDate,
                    completedAt, completedAt, task.id,
                ])
        }
        if let spawned {
            _ = try MaintenanceTask.deleteOne(db, key: spawned.id)
        }

        task.status = "upcoming"
        task.updatedAt = now
        try task.update(db)
        return spawned
    }
}
