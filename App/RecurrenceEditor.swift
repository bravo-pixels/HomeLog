import SwiftUI
import HomeLogCore

/// Structured editor for `repeat_interval` + `repeat_end`, styled after
/// Apple Reminders' Repeat/End Repeat rows: a top-level preset picker
/// (matching the Next.js app's `SIMPLE_INTERVALS` labels — Daily, Weekly,
/// Every 2 weeks, etc.) with "Custom" at the bottom revealing the
/// finer-grained rule editor (fixed interval / day of month / nth weekday)
/// in a popover, plus a separate End Repeat row/popover once anything
/// repeats. Same stored string formats as `Recurrence.swift` elsewhere in
/// the app.
///
/// Deliberately does *not* expose `repeat_anchor`: confirmed by reading the
/// Next.js source that no UI there ever sets it and no recurrence logic
/// ever reads it — it's a vestigial always-null column, not a feature to
/// port.
struct RecurrenceEditor: View {
    @Binding var repeatInterval: String
    @Binding var repeatEnd: String

    private enum CustomMode: String, CaseIterable, Identifiable {
        case simple, dayOfMonth, nthWeekday
        var id: String { rawValue }
        var label: String {
            switch self {
            case .simple: "Fixed interval"
            case .dayOfMonth: "Specific day of month"
            case .nthWeekday: "Nth weekday of month"
            }
        }
    }

    private enum Unit: String, CaseIterable, Identifiable {
        case days, weeks, months, years
        var id: String { rawValue }
        var label: String {
            switch self {
            case .days: "Day(s)"
            case .weeks: "Week(s)"
            case .months: "Month(s)"
            case .years: "Year(s)"
            }
        }
    }

    private enum EndMode: String, CaseIterable, Identifiable {
        case never, count, until
        var id: String { rawValue }
        var label: String {
            switch self {
            case .never: "Never"
            case .count: "After N occurrences"
            case .until: "On date"
            }
        }
    }

    private static let ordinals = [("1", "First"), ("2", "Second"), ("3", "Third"), ("4", "Fourth"), ("last", "Last")]
    private static let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    private static let customTag = "custom"

    /// Either one of `Recurrence.simpleIntervals`' raw values, or "custom".
    @State private var presetSelection = ""

    @State private var customMode: CustomMode = .simple
    @State private var intervalAmount = 1
    @State private var intervalUnit: Unit = .months
    @State private var dayOfMonth = 1
    @State private var isLastDayOfMonth = false
    @State private var nthOrdinal = "1"
    @State private var nthWeekday = 0
    @State private var isShowingCustomPopover = false

    @State private var endMode: EndMode = .never
    @State private var endCount = 1
    @State private var endDate = Date()
    @State private var isShowingEndPopover = false

    /// Guards the .onChange handlers from re-serializing while parseIncoming
    /// is still populating state from the incoming bindings.
    @State private var isInitializing = true

    var body: some View {
        Group {
            Picker("Repeat", selection: presetBinding) {
                ForEach(Recurrence.simpleIntervals, id: \.value) { option in
                    Text(option.label).tag(option.value)
                }
                Text("Custom").tag(Self.customTag)
            }

            if presetSelection == Self.customTag {
                summaryRow(title: "Custom Rule", value: Recurrence.describeInterval(repeatInterval)) {
                    isShowingCustomPopover = true
                }
                .popover(isPresented: $isShowingCustomPopover) { customRuleEditor }
            }

            if !presetSelection.isEmpty {
                summaryRow(title: "End Repeat", value: endSummary) {
                    isShowingEndPopover = true
                }
                .popover(isPresented: $isShowingEndPopover) { endRepeatEditor }
            }
        }
        .onAppear(perform: parseIncoming)
        .onChange(of: customMode) { syncRepeatInterval() }
        .onChange(of: intervalAmount) { syncRepeatInterval() }
        .onChange(of: intervalUnit) { syncRepeatInterval() }
        .onChange(of: dayOfMonth) { syncRepeatInterval() }
        .onChange(of: isLastDayOfMonth) { syncRepeatInterval() }
        .onChange(of: nthOrdinal) { syncRepeatInterval() }
        .onChange(of: nthWeekday) { syncRepeatInterval() }
        .onChange(of: endMode) { syncRepeatEnd() }
        .onChange(of: endCount) { syncRepeatEnd() }
        .onChange(of: endDate) { syncRepeatEnd() }
    }

    private func summaryRow(title: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                Text(value).foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .buttonStyle(.plain)
        .pointerCursor()
    }

    private var customRuleEditor: some View {
        Form {
            Picker("Frequency", selection: $customMode) {
                ForEach(CustomMode.allCases) { Text($0.label).tag($0) }
            }
            switch customMode {
            case .simple:
                Stepper(value: $intervalAmount, in: 1...365) {
                    Text("Every \(intervalAmount)")
                }
                Picker("Unit", selection: $intervalUnit) {
                    ForEach(Unit.allCases) { Text($0.label).tag($0) }
                }
            case .dayOfMonth:
                Picker("Day", selection: dayOfMonthSelection) {
                    ForEach(1...28, id: \.self) { day in Text("\(day)").tag(day) }
                    Text("Last day").tag(0)
                }
            case .nthWeekday:
                Picker("Which", selection: $nthOrdinal) {
                    ForEach(Self.ordinals, id: \.0) { value, label in Text(label).tag(value) }
                }
                Picker("Weekday", selection: $nthWeekday) {
                    ForEach(0..<7, id: \.self) { day in Text(Self.weekdays[day]).tag(day) }
                }
            }
        }
        .padding()
        .frame(width: 280)
    }

    private var endRepeatEditor: some View {
        Form {
            Picker("Ends", selection: $endMode) {
                ForEach(EndMode.allCases) { Text($0.label).tag($0) }
            }
            switch endMode {
            case .never:
                EmptyView()
            case .count:
                Stepper(value: $endCount, in: 1...999) {
                    Text("After \(endCount) time\(endCount == 1 ? "" : "s")")
                }
            case .until:
                DatePicker("Date", selection: $endDate, displayedComponents: .date)
            }
        }
        .padding()
        .frame(width: 280)
    }

    private var endSummary: String {
        switch endMode {
        case .never: "Never"
        case .count: "After \(endCount) time\(endCount == 1 ? "" : "s")"
        case .until: Recurrence.toDateOnlyString(endDate)
        }
    }

    private var presetBinding: Binding<String> {
        Binding(
            get: { presetSelection },
            set: { newValue in
                presetSelection = newValue
                syncRepeatInterval()
            }
        )
    }

    private var dayOfMonthSelection: Binding<Int> {
        Binding(
            get: { isLastDayOfMonth ? 0 : dayOfMonth },
            set: { newValue in
                isLastDayOfMonth = newValue == 0
                if newValue != 0 { dayOfMonth = newValue }
            }
        )
    }

    private func parseIncoming() {
        if repeatInterval.isEmpty {
            presetSelection = ""
        } else if Recurrence.simpleIntervals.contains(where: { $0.value == repeatInterval }) {
            presetSelection = repeatInterval
        } else {
            presetSelection = Self.customTag
            if let match = Self.simpleIntervalMatch(repeatInterval) {
                customMode = .simple
                intervalAmount = match.amount
                intervalUnit = match.unit
            } else if repeatInterval.hasPrefix("monthly-day-") {
                customMode = .dayOfMonth
                let value = repeatInterval.replacingOccurrences(of: "monthly-day-", with: "")
                if value == "last" {
                    isLastDayOfMonth = true
                } else {
                    isLastDayOfMonth = false
                    dayOfMonth = Int(value) ?? 1
                }
            } else if repeatInterval.hasPrefix("monthly-nth-") {
                customMode = .nthWeekday
                let parts = repeatInterval.split(separator: "-").map(String.init)
                if parts.count == 4 {
                    nthOrdinal = parts[2]
                    nthWeekday = Int(parts[3]) ?? 0
                }
            }
        }

        if repeatEnd.hasPrefix("count-") {
            endMode = .count
            endCount = Int(repeatEnd.replacingOccurrences(of: "count-", with: "")) ?? 1
        } else if repeatEnd.hasPrefix("until-") {
            endMode = .until
            endDate = Recurrence.parseDueDate(String(repeatEnd.dropFirst("until-".count))) ?? Date()
        } else {
            endMode = .never
        }

        isInitializing = false
    }

    private func syncRepeatInterval() {
        guard !isInitializing else { return }
        if presetSelection == Self.customTag {
            switch customMode {
            case .simple: repeatInterval = "\(intervalAmount)-\(intervalUnit.rawValue)"
            case .dayOfMonth: repeatInterval = isLastDayOfMonth ? "monthly-day-last" : "monthly-day-\(dayOfMonth)"
            case .nthWeekday: repeatInterval = "monthly-nth-\(nthOrdinal)-\(nthWeekday)"
            }
        } else {
            repeatInterval = presetSelection
        }
        syncRepeatEnd()
    }

    private func syncRepeatEnd() {
        guard !isInitializing else { return }
        guard !presetSelection.isEmpty else {
            repeatEnd = ""
            return
        }
        switch endMode {
        case .never: repeatEnd = ""
        case .count: repeatEnd = "count-\(endCount)"
        case .until: repeatEnd = "until-\(Recurrence.toDateOnlyString(endDate))"
        }
    }

    private static func simpleIntervalMatch(_ interval: String) -> (amount: Int, unit: Unit)? {
        let parts = interval.split(separator: "-")
        guard parts.count == 2, let amount = Int(parts[0]), let unit = Unit(rawValue: String(parts[1])) else { return nil }
        return (amount, unit)
    }
}
