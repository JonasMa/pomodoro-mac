import AppKit
import PomodoroEngine

final class MenuBarController: NSObject, MenuRendering {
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

        render(state: .idle, cyclePosition: 0)
    }

    func render(state: PomodoroState, cyclePosition: Int) {
        statusItem.button?.title = label(for: state)
        statusItem.menu = buildMenu(for: state, cyclePosition: cyclePosition)
    }

    private func label(for state: PomodoroState) -> String {
        switch state {
        case .idle:
            return ""
        case let .work(remaining):
            return " \(formattedTime(remaining))"
        case .awaitingMeetingEnd:
            return " \(formattedTime(0))"
        case let .breakRunning(remaining, _):
            return " B \(formattedTime(remaining))"
        case .breakElapsedAwaitingUnlock:
            return " Break done"
        }
    }

    private func buildMenu(for state: PomodoroState, cyclePosition: Int) -> NSMenu {
        let menu = NSMenu()

        switch state {
        case .idle:
            let item = NSMenuItem(title: "Start Work", action: #selector(startWork), keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        case let .work(remaining):
            let title = "Working - \(formattedTime(remaining))"
            menu.addItem(NSMenuItem(title: title, action: nil, keyEquivalent: ""))
            menu.addItem(cycleItem(for: cyclePosition))
        case .awaitingMeetingEnd:
            menu.addItem(NSMenuItem(title: "Working - \(formattedTime(0))", action: nil, keyEquivalent: ""))
            menu.addItem(cycleItem(for: cyclePosition))
        case let .breakRunning(remaining, locked):
            let prefix = locked ? "Break (Locked)" : "Break"
            let title = "\(prefix) - \(formattedTime(remaining))"
            menu.addItem(NSMenuItem(title: title, action: nil, keyEquivalent: ""))
            menu.addItem(cycleItem(for: cyclePosition))
        case .breakElapsedAwaitingUnlock:
            menu.addItem(NSMenuItem(title: "Break over - unlock to start work", action: nil, keyEquivalent: ""))
            menu.addItem(cycleItem(for: cyclePosition))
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

    private func cycleItem(for cyclePosition: Int) -> NSMenuItem {
        let item = NSMenuItem(
            title: "Cycle \(cyclePosition + 1)/4 to long break",
            action: nil,
            keyEquivalent: ""
        )
        item.isEnabled = false
        return item
    }

    private func formattedTime(_ remaining: Int) -> String {
        let minutes = remaining / 60
        let seconds = remaining % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
