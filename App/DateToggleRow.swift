import SwiftUI

/// Matches Apple Reminders' "Date" row: icon + label + the current value as
/// a subtitle, a trailing on/off toggle, and tapping the label area (while
/// enabled) reveals a full calendar in a popover — rather than a separate
/// always-visible toggle row plus a separate always-visible date control.
struct DateToggleRow: View {
    let icon: String
    let title: String
    @Binding var isEnabled: Bool
    @Binding var date: Date

    @State private var isShowingCalendar = false

    var body: some View {
        HStack {
            Button {
                if isEnabled { isShowingCalendar = true }
            } label: {
                HStack {
                    Image(systemName: icon)
                        .foregroundStyle(.secondary)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                        if isEnabled {
                            Text(date, style: .date)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            .pointerCursor()
            .disabled(!isEnabled)

            Spacer()

            Toggle("", isOn: $isEnabled.animation())
                .labelsHidden()
        }
        .popover(isPresented: $isShowingCalendar) {
            DatePicker("", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .padding()
        }
    }
}
