import SwiftUI

@main
struct pomodoroApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            PreferencesView(store: appDelegate.preferencesStore)
        }
    }
}
