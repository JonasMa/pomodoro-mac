import AppKit
import PomodoroEngine

final class MenuBarController: NSObject, MenuRendering, StatusItemPrompting, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    var onStart: () -> Void = {}
    var onPause: () -> Void = {}
    var onResume: () -> Void = {}
    var onSkip: () -> Void = {}
    var onReset: () -> Void = {}
    var onOpenPreferences: () -> Void = {}
    var onTakeBreak: () -> Void = {}
    var onSkipToNextWork: () -> Void = {}
    var onContinueEarly: () -> Void = {}
    var onPassiveDismiss: () -> Void = {}

    private lazy var popover: NSPopover = {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.delegate = self
        popover.contentViewController = NSViewController()
        popover.contentViewController?.view = NSView(frame: .zero)
        return popover
    }()

    private var isApplyingButtonAction = false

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

    func setPrompt(_ prompt: StatusItemPrompt?) {
        guard let prompt else {
            dismissPopover()
            return
        }

        popover.contentViewController?.view = makePopoverContentView(for: prompt)
        showPopover()
    }

    private func showPopover() {
        guard !popover.isShown else { return }
        guard let button = statusItem.button else {
            onPassiveDismiss()
            return
        }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    private func dismissPopover() {
        guard popover.isShown else { return }
        popover.performClose(nil)
    }

    private func label(for state: PomodoroState) -> String {
        switch state {
        case .idle:
            return ""
        case let .work(remaining):
            return " \(formattedTime(remaining))"
        case .awaitingMeetingEnd, .awaitingPostMeetingDecision:
            return " \(formattedTime(0))"
        case let .breakRunning(remaining, _):
            return " B \(formattedTime(remaining))"
        case .breakElapsedAwaitingUnlock:
            return " Break done"
        case let .paused(.work(remaining)):
            return " ⏸ \(formattedTime(remaining))"
        case let .paused(.breakRunning(remaining, _)):
            return " B ⏸ \(formattedTime(remaining))"
        }
    }

    private func buildMenu(for state: PomodoroState, cyclePosition: Int) -> NSMenu {
        let menu = NSMenu()

        let actions = controlItems(for: state)
        for action in actions {
            menu.addItem(action)
        }
        if !actions.isEmpty {
            menu.addItem(.separator())
        }

        switch state {
        case .idle:
            break
        case let .work(remaining):
            let title = "Working - \(formattedTime(remaining))"
            menu.addItem(NSMenuItem(title: title, action: nil, keyEquivalent: ""))
            menu.addItem(cycleItem(for: cyclePosition))
        case .awaitingMeetingEnd:
            menu.addItem(NSMenuItem(title: "Working - \(formattedTime(0))", action: nil, keyEquivalent: ""))
            menu.addItem(cycleItem(for: cyclePosition))
        case .awaitingPostMeetingDecision:
            menu.addItem(NSMenuItem(title: "Meeting ended - choose break", action: nil, keyEquivalent: ""))
            menu.addItem(cycleItem(for: cyclePosition))
        case let .breakRunning(remaining, locked):
            let prefix = locked ? "Break (Locked)" : "Break"
            let title = "\(prefix) - \(formattedTime(remaining))"
            menu.addItem(NSMenuItem(title: title, action: nil, keyEquivalent: ""))
            menu.addItem(cycleItem(for: cyclePosition))
        case .breakElapsedAwaitingUnlock:
            menu.addItem(NSMenuItem(title: "Break over - unlock to start work", action: nil, keyEquivalent: ""))
            menu.addItem(cycleItem(for: cyclePosition))
        case let .paused(.work(remaining)):
            menu.addItem(NSMenuItem(title: "Paused - Working \(formattedTime(remaining))", action: nil, keyEquivalent: ""))
            menu.addItem(cycleItem(for: cyclePosition))
        case let .paused(.breakRunning(remaining, locked)):
            let prefix = locked ? "Paused - Break (Locked)" : "Paused - Break"
            menu.addItem(NSMenuItem(title: "\(prefix) \(formattedTime(remaining))", action: nil, keyEquivalent: ""))
            menu.addItem(cycleItem(for: cyclePosition))
        }

        menu.addItem(.separator())
        menu.addItem(
            actionItem(
                title: "Preferences...",
                selector: #selector(openPreferences),
                keyEquivalent: ","
            )
        )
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

    private func controlItems(for state: PomodoroState) -> [NSMenuItem] {
        switch state {
        case .idle:
            return [actionItem(title: "Start Work", selector: #selector(startWork))]
        case .work, .breakRunning:
            return [
                actionItem(title: "Pause", selector: #selector(pause)),
                actionItem(title: "Skip", selector: #selector(skip)),
                actionItem(title: "Reset", selector: #selector(reset))
            ]
        case .paused:
            return [
                actionItem(title: "Resume", selector: #selector(resume)),
                actionItem(title: "Reset", selector: #selector(reset))
            ]
        case .awaitingMeetingEnd:
            return [
                actionItem(title: "Skip", selector: #selector(skip)),
                actionItem(title: "Reset", selector: #selector(reset))
            ]
        case .awaitingPostMeetingDecision:
            return [actionItem(title: "Reset", selector: #selector(reset))]
        case .breakElapsedAwaitingUnlock:
            return [
                actionItem(title: "Skip", selector: #selector(skip)),
                actionItem(title: "Reset", selector: #selector(reset))
            ]
        }
    }

    private func actionItem(title: String, selector: Selector, keyEquivalent: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: keyEquivalent)
        item.target = self
        return item
    }

    @objc private func startWork() {
        onStart()
    }

    @objc private func pause() {
        onPause()
    }

    @objc private func resume() {
        onResume()
    }

    @objc private func skip() {
        onSkip()
    }

    @objc private func reset() {
        onReset()
    }

    @objc private func openPreferences() {
        onOpenPreferences()
    }

    @objc private func takeBreakClicked() {
        isApplyingButtonAction = true
        defer { isApplyingButtonAction = false }
        if popover.isShown {
            popover.performClose(nil)
        }
        onTakeBreak()
    }

    @objc private func skipToNextWorkClicked() {
        isApplyingButtonAction = true
        defer { isApplyingButtonAction = false }
        if popover.isShown {
            popover.performClose(nil)
        }
        onSkipToNextWork()
    }

    @objc private func continueEarlyClicked() {
        isApplyingButtonAction = true
        defer { isApplyingButtonAction = false }
        if popover.isShown {
            popover.performClose(nil)
        }
        onContinueEarly()
    }

    @objc private func declineEarlyContinueClicked() {
        if popover.isShown {
            popover.performClose(nil)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        guard !isApplyingButtonAction else { return }
        onPassiveDismiss()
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

    private func makePopoverContentView(for prompt: StatusItemPrompt) -> NSView {
        switch prompt {
        case .postMeetingDecision:
            let container = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 96))

            let title = NSTextField(labelWithString: "Meeting ended")
            title.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
            title.frame = NSRect(x: 16, y: 64, width: 208, height: 20)
            container.addSubview(title)

            let takeBreak = NSButton(title: "Take break", target: self, action: #selector(takeBreakClicked))
            takeBreak.bezelStyle = .rounded
            takeBreak.keyEquivalent = "\r"
            takeBreak.frame = NSRect(x: 16, y: 16, width: 104, height: 32)
            container.addSubview(takeBreak)

            let skip = NSButton(title: "Skip to next work", target: self, action: #selector(skipToNextWorkClicked))
            skip.bezelStyle = .rounded
            skip.frame = NSRect(x: 124, y: 16, width: 104, height: 32)
            container.addSubview(skip)

            return container
        case .earlyUnlockContinue:
            let container = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 96))

            let title = NSTextField(labelWithString: "Continue early?")
            title.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
            title.frame = NSRect(x: 16, y: 64, width: 228, height: 20)
            container.addSubview(title)

            let continueEarly = NSButton(title: "Continue early", target: self, action: #selector(continueEarlyClicked))
            continueEarly.bezelStyle = .rounded
            continueEarly.keyEquivalent = "\r"
            continueEarly.frame = NSRect(x: 16, y: 16, width: 112, height: 32)
            container.addSubview(continueEarly)

            let keepBreak = NSButton(title: "Keep break", target: self, action: #selector(declineEarlyContinueClicked))
            keepBreak.bezelStyle = .rounded
            keepBreak.frame = NSRect(x: 132, y: 16, width: 112, height: 32)
            container.addSubview(keepBreak)

            return container
        }
    }
}
