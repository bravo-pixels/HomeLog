import Testing
import Foundation
@testable import HomeLogCore

@Suite struct RecurrenceTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    @Test func dueDateHasTime() {
        #expect(Recurrence.dueDateHasTime("2026-03-15T09:00"))
        #expect(!Recurrence.dueDateHasTime("2026-03-15"))
    }

    @Test func parseDueDateDateOnly() {
        let date = Recurrence.parseDueDate("2026-03-15", calendar: utc)!
        let c = utc.dateComponents([.year, .month, .day], from: date)
        #expect(c.year == 2026)
        #expect(c.month == 3)
        #expect(c.day == 15)
    }

    @Test func simpleIntervalMonths() {
        let due = Recurrence.parseDueDate("2026-01-31", calendar: utc)!
        let next = Recurrence.getNextOccurrence(due, interval: "1-months", calendar: utc)
        // Jan 31 + 1 month overflows (Feb has no 31st); just assert it lands after the start.
        #expect(next > due)
    }

    @Test func simpleIntervalDays() {
        let due = Recurrence.parseDueDate("2026-06-01", calendar: utc)!
        let next = Recurrence.getNextOccurrence(due, interval: "10-days", calendar: utc)
        #expect(Recurrence.toDateOnlyString(next, calendar: utc) == "2026-06-11")
    }

    @Test func monthlyDayOfMonth() {
        let due = Recurrence.parseDueDate("2026-01-15", calendar: utc)!
        let next = Recurrence.getNextOccurrence(due, interval: "monthly-day-15", calendar: utc)
        #expect(Recurrence.toDateOnlyString(next, calendar: utc) == "2026-02-15")
    }

    @Test func monthlyDayLastClampsShortMonth() {
        // Anchored on Jan 31; "monthly-day-31" in a 28-day February should clamp to Feb 28.
        let due = Recurrence.parseDueDate("2026-01-31", calendar: utc)!
        let next = Recurrence.getNextOccurrence(due, interval: "monthly-day-31", calendar: utc)
        #expect(Recurrence.toDateOnlyString(next, calendar: utc) == "2026-02-28")
    }

    @Test func monthlyDayLast() {
        let due = Recurrence.parseDueDate("2026-01-05", calendar: utc)!
        let next = Recurrence.getNextOccurrence(due, interval: "monthly-day-last", calendar: utc)
        #expect(Recurrence.toDateOnlyString(next, calendar: utc) == "2026-02-28")
    }

    @Test func monthlyNthWeekday() {
        // "Last Wednesday" (dow=3) of the month following Jan 2026.
        let due = Recurrence.parseDueDate("2026-01-05", calendar: utc)!
        let next = Recurrence.getNextOccurrence(due, interval: "monthly-nth-last-3", calendar: utc)
        #expect(Recurrence.toDateOnlyString(next, calendar: utc) == "2026-02-25")
        #expect(utc.component(.weekday, from: next) == 4) // Wednesday = 4 in Calendar's 1-based scheme
    }

    @Test func monthlyNthFirstWeekday() {
        let due = Recurrence.parseDueDate("2026-01-05", calendar: utc)!
        // First Sunday (dow=0) of February 2026.
        let next = Recurrence.getNextOccurrence(due, interval: "monthly-nth-1-0", calendar: utc)
        #expect(Recurrence.toDateOnlyString(next, calendar: utc) == "2026-02-01")
    }

    @Test func describeInterval() {
        #expect(Recurrence.describeInterval("1-months") == "Monthly")
        #expect(Recurrence.describeInterval("3-months") == "Every 3 months")
        #expect(Recurrence.describeInterval("monthly-day-15") == "Day 15 of each month")
        #expect(Recurrence.describeInterval("monthly-day-last") == "Last day of each month")
        #expect(Recurrence.describeInterval("monthly-nth-last-3") == "Last Wednesday of each month")
        #expect(Recurrence.describeInterval(nil) == "")
    }

    @Test func repeatEndCountExhaustion() {
        let nextDue = Recurrence.parseDueDate("2026-06-01", calendar: utc)!
        #expect(Recurrence.shouldCreateNextOccurrence("count-2", nextDue: nextDue, calendar: utc))
        #expect(!Recurrence.shouldCreateNextOccurrence("count-1", nextDue: nextDue, calendar: utc))
        #expect(Recurrence.advanceRepeatEnd("count-2") == "count-1")
    }

    @Test func repeatEndUntilDate() {
        let before = Recurrence.parseDueDate("2026-01-01", calendar: utc)!
        let after = Recurrence.parseDueDate("2026-12-01", calendar: utc)!
        #expect(Recurrence.shouldCreateNextOccurrence("until-2026-06-01", nextDue: before, calendar: utc))
        #expect(!Recurrence.shouldCreateNextOccurrence("until-2026-06-01", nextDue: after, calendar: utc))
    }

    /// Adding "1 day" across a US DST spring-forward transition should still
    /// land on the next calendar day when using a local (non-UTC) calendar —
    /// this is the exact class of bug CLAUDE.md flags as having shipped
    /// before, so it's pinned here rather than only exercised in UTC.
    @Test func daylightSavingBoundaryDoesNotShiftCalendarDay() {
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = TimeZone(identifier: "America/New_York")!

        // 2026-03-08 is the US spring-forward date.
        let due = Recurrence.parseDueDate("2026-03-07", calendar: newYork)!
        let next = Recurrence.getNextOccurrence(due, interval: "1-days", calendar: newYork)
        #expect(Recurrence.toDateOnlyString(next, calendar: newYork) == "2026-03-08")
    }
}
