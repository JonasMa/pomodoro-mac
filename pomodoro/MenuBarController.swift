import AppKit
import PomodoroEngine

final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    var onStart: () -> Void = {}

    override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        if let button = statusItem.button {
            let image = NSImage(named: NSImage.Name("MenuBarIcon"))
                ?? NSImage(systemSymbolName: "timer", accessibilityDescription: "Pomodoro")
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
            let minutes = remaining / 60
            let seconds = remaining % 60
            return String(format: " %02d:%02d", minutes, seconds)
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
            let minutes = remaining / 60
            let seconds = remaining % 60
            let title = String(format: "Working - %02d:%02d", minutes, seconds)
            menu.addItem(NSMenuItem(title: title, action: nil, keyEquivalent: ""))
        case .done:
            menu.addItem(NSMenuItem(title: "Done", action: nil, keyEquivalent: ""))
        }

        menu.addItem(.separator())
        menu.addItem(
            NSMenuItem(
                title: "Quit Pomodoro",
                action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q"
            )
        )
        return menu
    }

    @objc private func startWork() {
        onStart()
    }
}
