import AppKit
import PomodoroEngine

final class MenuBarController {
    private let statusItem: NSStatusItem
    var onStart: () -> Void = {}

    init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let image = NSImage(named: "icon") ?? NSImage(systemSymbolName: "timer", accessibilityDescription: "Pomodoro")
            image?.size = NSSize(width: 18, height: 18)
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageLeft
        }
        render(state: .idle)
    }

    func render(state: PomodoroState) {
        statusItem.button?.title = label(for: state)
        statusItem.menu = buildMenu(for: state)
    }

    private func label(for state: PomodoroState) -> String {
        switch state {
        case .idle, .done:
            return ""
        case .work(let remaining):
            let m = remaining / 60
            let s = remaining % 60
            return String(format: " %02d:%02d", m, s)
        }
    }

    private func buildMenu(for state: PomodoroState) -> NSMenu {
        let menu = NSMenu()
        switch state {
        case .idle:
            let item = NSMenuItem(title: "Start Work", action: #selector(startWork), keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        case .work(let remaining):
            let m = remaining / 60
            let s = remaining % 60
            let title = String(format: "Working — %02d:%02d", m, s)
            menu.addItem(NSMenuItem(title: title, action: nil, keyEquivalent: ""))
        case .done:
            menu.addItem(NSMenuItem(title: "Done", action: nil, keyEquivalent: ""))
        }
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Pomodoro", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
        return menu
    }

    @objc private func startWork() {
        onStart()
    }
}
