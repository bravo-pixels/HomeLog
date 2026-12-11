import SwiftUI

/// A curated set of SF Symbols relevant to home systems (water, electrical,
/// HVAC, etc.), each with a fixed accent color, rather than a full
/// system-wide symbol browser rendered in flat gray.
enum SystemIcon {
    static let choices: [(symbol: String, color: Color)] = [
        ("gearshape.fill", .gray),
        ("house.fill", .brown),
        ("bolt.fill", .yellow),
        ("drop.fill", .blue),
        ("flame.fill", .orange),
        ("wind", .teal),
        ("thermometer", .red),
        ("snowflake", .cyan),
        ("sun.max.fill", .yellow),
        ("leaf.fill", .green),
        ("wrench.and.screwdriver.fill", .gray),
        ("battery.100", .green),
        ("shield.fill", .indigo),
        ("wifi", .blue),
        ("car.fill", .gray),
        ("sparkles", .pink),
        ("trash.fill", .gray),
        ("flowchart.fill", .purple),
    ]

    static let commonEmoji = [
        "🔋", "💧", "🔥", "🌿", "❄️", "☀️", "🔧", "🏠",
        "⚡️", "🌬️", "🛡️", "📶", "🚗", "✨", "🗑️", "🌡️",
    ]

    static let `default` = "gearshape.fill"

    static func color(for symbol: String?) -> Color {
        choices.first(where: { $0.symbol == symbol })?.color ?? .secondary
    }

    /// SF Symbol names are always plain ASCII identifiers; emoji never are —
    /// a reliable way to tell which rendering path a stored `icon` value
    /// needs without a separate "kind" field.
    static func isEmoji(_ icon: String) -> Bool {
        icon.contains { !$0.isASCII }
    }
}

/// Renders a stored `icon` value (SF Symbol name or emoji) consistently
/// wherever a system's icon appears — list rows, the detail header, and the
/// picker button itself.
struct SystemIconView: View {
    let icon: String?
    var font: Font = .body

    var body: some View {
        if let icon, SystemIcon.isEmoji(icon) {
            Text(icon).font(font)
        } else {
            Image(systemName: icon ?? SystemIcon.default)
                .font(font)
                .foregroundStyle(SystemIcon.color(for: icon ?? SystemIcon.default))
        }
    }
}

/// Button showing the current icon; tapping it opens a Symbols/Emoji picker
/// in a popover.
struct IconPicker: View {
    @Binding var icon: String?

    @State private var isShowingPicker = false
    @State private var mode: Mode = .symbols
    @State private var customEmoji = ""

    private enum Mode: String, CaseIterable, Identifiable {
        case symbols = "Symbols"
        case emoji = "Emoji"
        var id: String { rawValue }
    }

    private let columns = Array(repeating: GridItem(.fixed(36)), count: 6)

    var body: some View {
        Button {
            isShowingPicker = true
        } label: {
            SystemIconView(icon: icon, font: .title2)
                .frame(width: 36, height: 36)
        }
        .buttonStyle(.bordered)
        .pointerCursor()
        .popover(isPresented: $isShowingPicker) {
            VStack(spacing: 12) {
                Picker("", selection: $mode) {
                    ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                switch mode {
                case .symbols:
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(SystemIcon.choices, id: \.symbol) { choice in
                            Button {
                                icon = choice.symbol
                                isShowingPicker = false
                            } label: {
                                Image(systemName: choice.symbol)
                                    .foregroundStyle(choice.color)
                                    .font(.title3)
                                    .frame(width: 32, height: 32)
                                    .background(choice.symbol == icon ? choice.color.opacity(0.2) : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .pointerCursor()
                        }
                    }
                case .emoji:
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(SystemIcon.commonEmoji, id: \.self) { emoji in
                            Button {
                                icon = emoji
                                isShowingPicker = false
                            } label: {
                                Text(emoji)
                                    .font(.title3)
                                    .frame(width: 32, height: 32)
                                    .background(emoji == icon ? Color.accentColor.opacity(0.2) : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .pointerCursor()
                        }
                    }
                    TextField("Other emoji", text: $customEmoji)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: customEmoji) { _, newValue in
                            guard let last = newValue.last else { return }
                            icon = String(last)
                            isShowingPicker = false
                        }
                }
            }
            .padding()
            .frame(width: 260)
        }
    }
}
