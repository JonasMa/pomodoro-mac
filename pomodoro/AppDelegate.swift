import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    let preferencesStore = PreferencesStore()
    private var coordinator: AppCoordinator?

    func applicationDidFinishLaunching(_ notification: Notification) {
        coordinator = AppCoordinator(preferencesStore: preferencesStore)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
