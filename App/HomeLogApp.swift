import AppKit
import SwiftUI
import HomeLogCore

@main
struct HomeLogApp: App {
    // Under XCTest the app is only the tests' host; each test opens its own
    // temporary database instead of the bookmarked one.
    @State private var appModel = AppModel(
        openSavedFolder: ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
            && ProcessInfo.processInfo.environment["XCTestSessionIdentifier"] == nil
    )
    @AppStorage(AppearancePreference.storageKey) private var appearanceRawValue = AppearancePreference.system.rawValue

    init() {
        // Applied here (not just reactively) so the very first frame already
        // renders in the stored preference rather than flashing system
        // appearance first.
        let stored = UserDefaults.standard.string(forKey: AppearancePreference.storageKey) ?? AppearancePreference.system.rawValue
        // `NSApp` is an implicitly-unwrapped global that isn't assigned yet this
        // early in a SwiftUI App's init() — NSApplication.shared is the safe
        // equivalent (lazily creates the instance rather than force-unwrapping
        // a not-yet-set global), and crashed here before this fix.
        NSApplication.shared.appearance = (AppearancePreference(rawValue: stored) ?? .system).nsAppearance
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appModel)
                .onChange(of: appearanceRawValue) { _, newValue in
                    NSApplication.shared.appearance = (AppearancePreference(rawValue: newValue) ?? .system).nsAppearance
                }
        }

        Settings {
            SettingsView()
                .environment(appModel)
        }
    }
}
