import Foundation

/// Ported from the Next.js app's `lib/recurrence.ts`. Same stored formats:
///
///   Simple interval:  "{n}-{unit}"            e.g. "3-months", "1-years", "10-days"
///   Day of month:      "monthly-day-{d}"       e.g. "monthly-day-15" -> 15th of each month
///                       "monthly-day-last"     -> last day of each month
///   Nth weekday:        "monthly-nth-{n}-{dow}" e.g. "monthly-nth-last-3" -> last Wednesday
///                       n: 1,2,3,4,last   dow: 0(Sun)-6(Sat), matching JS Date.getDay()
///
/// Uses `Calendar`-based arithmetic throughout rather than raw
/// millisecond/epoch math, which is inherently DST-safe: adding "1 day"
/// through a calendar respects calendar-day boundaries across a spring-
/// forward/fall-back transition, where adding 86_400_000ms to an epoch
/// value would not. The source file's own history includes a due-date bug
/// from this class of issue (see CLAUDE.md's "Known gotchas") — this port
/// avoids the pattern that caused it rather than replicating it.
public enum Recurrence {
    public struct Option: Equatable, Sendable {
        public let value: String
        public let label: String

        public init(value: String, label: String) {
            self.value = value
            self.label = label
        }
    }

    public static let simpleIntervals: [Option] = [
        Option(value: "", label: "No repeat"),
        Option(value: "1-days", label: "Daily"),
        Option(value: "1-weeks", label: "Weekly"),
        Option(value: "2-weeks", label: "Every 2 weeks"),
        Option(value: "1-months", label: "Monthly"),
        Option(value: "3-months", label: "Every 3 months"),
        Option(value: "6-months", label: "Every 6 months"),
        Option(value: "1-years", label: "Annually"),
        Option(value: "2-years", label: "Every 2 years"),
        Option(value: "5-years", label: "Every 5 years"),
    ]

    private static let weekdayNames = [
        "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday",
    ]
    private static let nthNames: [String: String] = [
        "1": "First", "2": "Second", "3": "Third", "4": "Fourth", "last": "Last",
    ]

    public static func describeInterval(_ interval: String?) -> String {
        guard let interval, !interval.isEmpty else { return "" }

        if let simple = simpleIntervals.first(where: { $0.value == interval }) {
            return simple.label
        }
        if let match = simpleIntervalMatch(interval) {
            let unit = String(match.unit.dropLast()) // singularize
            return match.amount == 1 ? "Every \(unit)" : "Every \(match.amount) \(unit)s"
        }
        if interval.hasPrefix("monthly-day-") {
            let day = interval.replacingOccurrences(of: "monthly-day-", with: "")
            return day == "last" ? "Last day of each month" : "Day \(day) of each month"
        }
        if interval.hasPrefix("monthly-nth-") {
            let parts = interval.split(separator: "-").map(String.init) // ["monthly","nth",nth,dow]
            guard parts.count == 4, let dow = Int(parts[3]), (0...6).contains(dow) else { return interval }
            return "\(nthNames[parts[2]] ?? parts[2]) \(weekdayNames[dow]) of each month"
        }
        return interval
    }

    private static func simpleIntervalMatch(_ interval: String) -> (amount: Int, unit: String)? {
        let parts = interval.split(separator: "-")
        guard parts.count == 2, let amount = Int(parts[0]) else { return nil }
        let unit = String(parts[1])
        guard ["days", "weeks", "months", "years"].contains(unit) else { return nil }
        return (amount, unit)
    }

    /// Parses a stored 'YYYY-MM-DD' or 'YYYY-MM-DDTHH:MM' due-date string
    /// using local calendar components (mirrors `parseDueDate` in the TS
    /// source, which exists specifically to avoid `new Date('YYYY-MM-DD')`
    /// parsing as UTC midnight and reading back a day early/late in other
    /// timezones).
    public static func parseDueDate(_ s: String, calendar: Calendar = .current) -> Date? {
        let parts = s.split(separator: "T", maxSplits: 1)
        let dateParts = parts[0].split(separator: "-").compactMap { Int($0) }
        guard dateParts.count == 3 else { return nil }

        var components = DateComponents()
        components.year = dateParts[0]
        components.month = dateParts[1]
        components.day = dateParts[2]
        if parts.count > 1 {
            let timeParts = parts[1].split(separator: ":").compactMap { Int($0) }
            components.hour = timeParts.first
            components.minute = timeParts.count > 1 ? timeParts[1] : nil
        }
        return calendar.date(from: components)
    }

    /// Whether a stored due-date string carries a time of day
    /// ('YYYY-MM-DDTHH:MM') rather than being date-only ('YYYY-MM-DD').
    public static func dueDateHasTime(_ s: String) -> Bool {
        s.contains("T")
    }

    public static func getNextOccurrence(_ currentDue: Date, interval: String, calendar: Calendar = .current) -> Date {
        if let match = simpleIntervalMatch(interval) {
            var delta = DateComponents()
            switch match.unit {
            case "days": delta.day = match.amount
            case "weeks": delta.day = match.amount * 7
            case "months": delta.month = match.amount
            case "years": delta.year = match.amount
            default: break
            }
            return calendar.date(byAdding: delta, to: currentDue) ?? currentDue
        }

        if interval.hasPrefix("monthly-day-") {
            let dayStr = interval.replacingOccurrences(of: "monthly-day-", with: "")
            let (year, month) = nextMonth(after: currentDue, calendar: calendar)
            if dayStr == "last" {
                return dateForDay(lastDayOfMonth(year: year, month: month, calendar: calendar), year: year, month: month, calendar: calendar)
            }
            guard let requestedDay = Int(dayStr) else { return currentDue }
            let day = min(requestedDay, lastDayOfMonth(year: year, month: month, calendar: calendar))
            return dateForDay(day, year: year, month: month, calendar: calendar)
        }

        if interval.hasPrefix("monthly-nth-") {
            let parts = interval.split(separator: "-").map(String.init) // ["monthly","nth",nth,dow]
            guard parts.count == 4, let dow = Int(parts[3]) else { return currentDue }
            let (year, month) = nextMonth(after: currentDue, calendar: calendar)
            return nthWeekday(year: year, month: month, jsWeekday: dow, nth: parts[2], calendar: calendar)
        }

        return currentDue
    }

    private static func nextMonth(after date: Date, calendar: Calendar) -> (year: Int, month: Int) {
        let components = calendar.dateComponents([.year, .month], from: date)
        var year = components.year!
        var month = components.month! + 1
        if month > 12 { month = 1; year += 1 }
        return (year, month)
    }

    private static func lastDayOfMonth(year: Int, month: Int, calendar: Calendar) -> Int {
        let firstOfMonth = calendar.date(from: DateComponents(year: year, month: month, day: 1))!
        return calendar.range(of: .day, in: .month, for: firstOfMonth)!.count
    }

    private static func dateForDay(_ day: Int, year: Int, month: Int, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    /// `jsWeekday` matches JS `Date.getDay()`: 0=Sunday...6=Saturday.
    /// `Calendar.component(.weekday)` is 1=Sunday...7=Saturday, hence the +1.
    private static func nthWeekday(year: Int, month: Int, jsWeekday: Int, nth: String, calendar: Calendar) -> Date {
        let targetWeekday = jsWeekday + 1
        if nth == "last" {
            let last = dateForDay(lastDayOfMonth(year: year, month: month, calendar: calendar), year: year, month: month, calendar: calendar)
            let lastWeekday = calendar.component(.weekday, from: last)
            let offset = (lastWeekday - targetWeekday + 7) % 7
            return calendar.date(byAdding: .day, value: -offset, to: last)!
        }
        guard let n = Int(nth) else { return dateForDay(1, year: year, month: month, calendar: calendar) }
        let first = dateForDay(1, year: year, month: month, calendar: calendar)
        let firstWeekday = calendar.component(.weekday, from: first)
        let offset = (targetWeekday - firstWeekday + 7) % 7
        let day = 1 + offset + (n - 1) * 7
        return dateForDay(day, year: year, month: month, calendar: calendar)
    }

    // Recurrence end condition format (stored as a single string in repeat_end):
    //   Never (repeats indefinitely): "" or nil
    //   After N more occurrences:     "count-{n}"
    //   On or before a date:          "until-{date}"

    public static func describeRepeatEnd(_ repeatEnd: String?) -> String {
        guard let repeatEnd, !repeatEnd.isEmpty else { return "" }
        if repeatEnd.hasPrefix("count-") {
            let n = repeatEnd.replacingOccurrences(of: "count-", with: "")
            return ", \(n) time\(n == "1" ? "" : "s") left"
        }
        if repeatEnd.hasPrefix("until-") {
            return ", until \(repeatEnd.replacingOccurrences(of: "until-", with: ""))"
        }
        return ""
    }

    public static func shouldCreateNextOccurrence(_ repeatEnd: String?, nextDue: Date, calendar: Calendar = .current) -> Bool {
        guard let repeatEnd, !repeatEnd.isEmpty else { return true }
        if repeatEnd.hasPrefix("count-") {
            let n = Int(repeatEnd.replacingOccurrences(of: "count-", with: "")) ?? 0
            return n > 1
        }
        if repeatEnd.hasPrefix("until-") {
            guard let until = parseDueDate(String(repeatEnd.dropFirst("until-".count)), calendar: calendar) else { return true }
            return nextDue <= until
        }
        return true
    }

    public static func advanceRepeatEnd(_ repeatEnd: String?) -> String? {
        guard let repeatEnd, !repeatEnd.isEmpty else { return nil }
        if repeatEnd.hasPrefix("count-") {
            let n = Int(repeatEnd.replacingOccurrences(of: "count-", with: "")) ?? 0
            return "count-\(n - 1)"
        }
        return repeatEnd
    }

    public static func toDateOnlyString(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    public static func toDateTimeString(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(format: "%04d-%02d-%02dT%02d:%02d", c.year!, c.month!, c.day!, c.hour!, c.minute!)
    }
}
