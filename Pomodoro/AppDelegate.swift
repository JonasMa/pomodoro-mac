import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var coordinator: AppCoordinator?

    func applicationDidFinishLaunching(_ notification: Notification) {
        diagLog("Pomodoro: applicationDidFinishLaunching")
        coordinator = AppCoordinator()
        diagLog("Pomodoro: coordinator created")
    }

    func applicationWillTerminate(_ notification: Notification) {
        diagLog("Pomodoro: applicationWillTerminate")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
