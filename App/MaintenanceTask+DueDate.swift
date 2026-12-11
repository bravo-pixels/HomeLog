import Foundation
import HomeLogCore

extension MaintenanceTask {
    /// The due date as text: the date in the given style, plus the time
    /// only when the task has one, so date-only tasks read as before.
    func dueDateText(dateStyle: Date.FormatStyle.DateStyle) -> String? {
        guard let dueDate, let date = Recurrence.parseDueDate(dueDate) else { return nil }
        return date.formatted(date: dateStyle, time: Recurrence.dueDateHasTime(dueDate) ? .shortened : .omitted)
    }
}
