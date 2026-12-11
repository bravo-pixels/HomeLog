import SwiftUI

/// Companion to `DateToggleRow`, matching Apple Reminders' "Time" row: icon
/// + label + the current time as a subtitle, a trailing on/off toggle, and
/// tapping the label area (while enabled) reveals a time field in a popover.
/// Binds to the same `Date` as the date row; only its time of day is edited.
struct TimeToggleRow: View {
    let icon: String
    let title: String
    @Binding var isEnabled: Bool
    @Binding var date: Date

    @State private var isShowingPicker = false

    var body: some View {
        HStack {
            Button {
                if isEnabled { isShowingPicker = true }
            } label: {
                HStack {
                    Image(systemName: icon)
                        .foregroundStyle(.secondary)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                        if isEnabled {
                            Text(date, style: .time)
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
        .popover(isPresented: $isShowingPicker) {
            DatePicker("", selection: $date, displayedComponents: .hourAndMinute)
                .datePickerStyle(.stepperField)
                .labelsHidden()
                .padding()
        }
    }
}
