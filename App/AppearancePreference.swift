import AppKit

/// User-facing override of the app's appearance, independent of (but
/// defaulting to) the macOS system setting. Stored as a raw String via
/// @AppStorage under the "appearancePreference" key.
enum AppearancePreference: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// nil means "follow the system setting" — NSApplication.appearance
    /// treats a nil value that way.
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    static let storageKey = "appearancePreference"
}
