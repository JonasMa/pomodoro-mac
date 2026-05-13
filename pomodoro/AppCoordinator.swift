import AppKit
import Foundation
import MeetingDetector
import PomodoroEngine

protocol PomodoroEngineDriving: AnyObject {
    var state: PomodoroState { get }
    var cyclePosition: Int { get }
    func handle(_ event: PomodoroEvent) -> [PomodoroEffect]
    func updateDurations(workDuration: Int, shortBreakDuration: Int, longBreakDuration: Int)
}

protocol MenuRendering: AnyObject {
    var onStart: () -> Void { get set }
    var onPause: () -> Void { get set }
    var onResume: () -> Void { get set }
    var onSkip: () -> Void { get set }
    var onReset: () -> Void { get set }
    var onOpenPreferences: () -> Void { get set }
    func render(state: PomodoroState, cyclePosition: Int)
}

enum StatusItemPrompt: Equatable {
    case postMeetingDecision
    case earlyUnlockContinue
}

protocol StatusItemPrompting: AnyObject {
    var onTakeBreak: () -> Void { get set }
    var onSkipToNextWork: () -> Void { get set }
    var onContinueEarly: () -> Void { get set }
    var onPassiveDismiss: () -> Void { get set }
    func setPrompt(_ prompt: StatusItemPrompt?)
}

protocol ScreenLocking {
    func lockScreen()
}

protocol Notifying {
    func requestAuthorization()
    func postLockedBreakStartedNotification(durationSeconds: Int)
    func cancelLockedBreakStartedNotification()
    func playBreakEndedSound()
    func postBreakEndedNotification()
    func postWorkStartedNotification()
    func cancelBreakEndedNotification()
}

protocol UnlockObserving: AnyObject {
    var onUnlock: (() -> Void)? { get set }
}

protocol TickScheduling {
    func start(_ onTick: @escaping () -> Void)
    func stop()
}

protocol MeetingDetecting: AnyObject {
    var isMeetingActive: Bool { get }
    func startPolling(every interval: TimeInterval, onChange: @escaping (Bool) -> Void)
    func stopPolling()
}

final class EngineDriver: PomodoroEngineDriving {
    private var engine: PomodoroEngine

    var state: PomodoroState {
        engine.state
    }

    var cyclePosition: Int {
        engine.cyclePosition
    }

    init(engine: PomodoroEngine = PomodoroEngine()) {
        self.engine = engine
    }

    func handle(_ event: PomodoroEvent) -> [PomodoroEffect] {
        engine.handle(event)
    }

    func updateDurations(workDuration: Int, shortBreakDuration: Int, longBreakDuration: Int) {
        engine.updateDurations(
            workDuration: workDuration,
            shortBreakDuration: shortBreakDuration,
            longBreakDuration: longBreakDuration
        )
    }
}

final class RunLoopTickScheduler: TickScheduling {
    private var timer: Timer?

    func start(_ onTick: @escaping () -> Void) {
        guard timer == nil else { return }

        let timer = Timer(timeInterval: 1, repeats: true) { _ in
            onTick()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }
}

final class SystemMeetingDetector: MeetingDetecting {
    private let detector: MeetingDetector

    init(detector: MeetingDetector = MeetingDetector()) {
        self.detector = detector
    }

    var isMeetingActive: Bool {
        detector.isMeetingActive
    }

    func startPolling(every interval: TimeInterval, onChange: @escaping (Bool) -> Void) {
        detector.startPolling(every: interval, onChange: onChange)
    }

    func stopPolling() {
        detector.stopPolling()
    }
}

final class AppCoordinator {
    private let engine: any PomodoroEngineDriving
    private let menuBar: any MenuRendering
    private let prompt: any StatusItemPrompting
    private let screenLocker: any ScreenLocking
    private let notifier: any Notifying
    private let unlockObserver: any UnlockObserving
    private let tickScheduler: any TickScheduling
    private let meetingDetector: any MeetingDetecting
    private let preferencesStore: any PreferencesStoring
    private var isTicking = false
    private var isApplyingPromptAction = false
    private var currentPrompt: StatusItemPrompt?

    convenience init() {
        self.init(preferencesStore: PreferencesStore())
    }

    convenience init(preferencesStore: any PreferencesStoring) {
        let menuBar = MenuBarController()
        self.init(
            menuBar: menuBar,
            prompt: menuBar,
            preferencesStore: preferencesStore
        )
    }

    init(
        engine: any PomodoroEngineDriving = EngineDriver(),
        menuBar: any MenuRendering,
        prompt: any StatusItemPrompting,
        screenLocker: any ScreenLocking = SystemScreenLocker(),
        notifier: any Notifying = Notifier(),
        unlockObserver: any UnlockObserving = UnlockObserver(),
        tickScheduler: any TickScheduling = RunLoopTickScheduler(),
        meetingDetector: any MeetingDetecting = SystemMeetingDetector(),
        preferencesStore: any PreferencesStoring = PreferencesStore()
    ) {
        self.engine = engine
        self.menuBar = menuBar
        self.prompt = prompt
        self.screenLocker = screenLocker
        self.notifier = notifier
        self.unlockObserver = unlockObserver
        self.tickScheduler = tickScheduler
        self.meetingDetector = meetingDetector
        self.preferencesStore = preferencesStore

        self.engine.updateDurations(
            workDuration: preferencesStore.workDuration,
            shortBreakDuration: preferencesStore.shortBreakDuration,
            longBreakDuration: preferencesStore.longBreakDuration
        )
        self.preferencesStore.onChange = { [weak self] in
            guard let self else { return }
            self.engine.updateDurations(
                workDuration: self.preferencesStore.workDuration,
                shortBreakDuration: self.preferencesStore.shortBreakDuration,
                longBreakDuration: self.preferencesStore.longBreakDuration
            )
        }

        menuBar.onStart = { [weak self] in
            self?.handle(.start)
        }
        menuBar.onPause = { [weak self] in
            self?.handle(.pause)
        }
        menuBar.onResume = { [weak self] in
            self?.handle(.resume)
        }
        menuBar.onSkip = { [weak self] in
            self?.handle(.skip)
        }
        menuBar.onReset = { [weak self] in
            self?.handle(.reset)
        }
        menuBar.onOpenPreferences = { [weak self] in
            self?.openSettingsWindow()
        }
        unlockObserver.onUnlock = { [weak self] in
            self?.handle(.screenUnlocked)
        }
        prompt.onTakeBreak = { [weak self] in
            self?.applyDecision(.takeBreak)
        }
        prompt.onSkipToNextWork = { [weak self] in
            self?.applyDecision(.skipToNextWork)
        }
        prompt.onContinueEarly = { [weak self] in
            guard let self else { return }
            self.applyPromptAction {
                self.handle(.skip)
            }
        }
        prompt.onPassiveDismiss = { [weak self] in
            self?.handlePromptPassiveDismiss()
        }

        notifier.requestAuthorization()
        menuBar.render(state: engine.state, cyclePosition: engine.cyclePosition)
        updatePrompt(to: initialPrompt(for: engine.state))
        syncMeetingPolling(from: nil, to: engine.state)
        syncTimer()
    }

    deinit {
        preferencesStore.onChange = nil
        meetingDetector.stopPolling()
        tickScheduler.stop()
    }

    func handle(_ event: PomodoroEvent) {
        let previousState = engine.state
        var effects = engine.handle(event)

        if case .work(remaining: 0) = engine.state {
            effects += engine.handle(.meetingActive(meetingDetector.isMeetingActive))
        }

        syncMeetingPolling(from: previousState, to: engine.state)

        // Cancel any pending break-ended notification when leaving
        // breakElapsedAwaitingUnlock — covers screenUnlocked, skip, and reset.
        // Kills the 1-second race where the banner fires after the next state begins.
        if isBreakElapsedAwaitingUnlock(previousState),
           !isBreakElapsedAwaitingUnlock(engine.state)
        {
            notifier.cancelBreakEndedNotification()
        }

        if isLockedBreak(previousState),
           !isLockedBreak(engine.state)
        {
            notifier.cancelLockedBreakStartedNotification()
        }

        for effect in effects {
            apply(effect)
        }
        menuBar.render(state: engine.state, cyclePosition: engine.cyclePosition)
        syncPrompt(previousState: previousState, event: event, newState: engine.state)

        if shouldPostAutomaticWorkStartedNotification(
            previousState: previousState,
            event: event,
            newState: engine.state
        ) {
            notifier.postWorkStartedNotification()
        }

        syncTimer()
    }

    private func applyDecision(_ decision: PostMeetingDecision) {
        applyPromptAction {
            handle(.postMeetingDecision(decision))
        }
    }

    private func applyPromptAction(_ action: () -> Void) {
        isApplyingPromptAction = true
        defer { isApplyingPromptAction = false }
        action()
    }

    private func apply(_ effect: PomodoroEffect) {
        switch effect {
        case .lockScreen:
            if case let .breakRunning(remaining, true) = engine.state {
                notifier.postLockedBreakStartedNotification(durationSeconds: remaining)
            }
            screenLocker.lockScreen()
        case .playBreakEndedSound:
            if preferencesStore.soundEnabled {
                notifier.playBreakEndedSound()
            }
        case .postLockScreenNotification:
            notifier.postBreakEndedNotification()
        }
    }

    private func openSettingsWindow() {
        guard
            let appMenu = NSApp.mainMenu?.items.first?.submenu,
            let settingsIndex = appMenu.items.firstIndex(where: { $0.keyEquivalent == "," && $0.isEnabled })
        else {
            return
        }

        appMenu.performActionForItem(at: settingsIndex)
    }

    private func syncTimer() {
        let shouldRun = switch engine.state {
        case .work, .breakRunning:
            true
        case .idle, .awaitingMeetingEnd, .awaitingPostMeetingDecision, .breakElapsedAwaitingUnlock, .paused:
            false
        }

        if shouldRun, !isTicking {
            tickScheduler.start { [weak self] in
                self?.handle(.tick)
            }
            isTicking = true
        } else if !shouldRun, isTicking {
            tickScheduler.stop()
            isTicking = false
        }
    }

    private func syncMeetingPolling(from previousState: PomodoroState?, to newState: PomodoroState) {
        let wasAwaitingMeetingEnd = previousState.map(isAwaitingMeetingEnd(_:)) ?? false
        let isAwaitingMeetingEndNow = isAwaitingMeetingEnd(newState)

        if isAwaitingMeetingEndNow, !wasAwaitingMeetingEnd {
            meetingDetector.startPolling(every: 2.0) { [weak self] isActive in
                self?.handle(.meetingActive(isActive))
            }
        } else if wasAwaitingMeetingEnd, !isAwaitingMeetingEndNow {
            meetingDetector.stopPolling()
        }
    }

    private func isAwaitingMeetingEnd(_ state: PomodoroState) -> Bool {
        if case .awaitingMeetingEnd = state {
            return true
        }

        return false
    }

    private func isAwaitingPostMeetingDecision(_ state: PomodoroState) -> Bool {
        if case .awaitingPostMeetingDecision = state {
            return true
        }

        return false
    }

    private func isBreakElapsedAwaitingUnlock(_ state: PomodoroState?) -> Bool {
        if case .breakElapsedAwaitingUnlock = state {
            return true
        }

        return false
    }

    private func isLockedBreak(_ state: PomodoroState?) -> Bool {
        if case .breakRunning(remaining: _, locked: true) = state {
            return true
        }

        return false
    }

    private func initialPrompt(for state: PomodoroState) -> StatusItemPrompt? {
        if isAwaitingPostMeetingDecision(state) {
            return .postMeetingDecision
        }

        return nil
    }

    private func syncPrompt(previousState: PomodoroState, event: PomodoroEvent, newState: PomodoroState) {
        var nextPrompt = currentPrompt

        switch currentPrompt {
        case .postMeetingDecision? where !isAwaitingPostMeetingDecision(newState):
            nextPrompt = nil
        case .earlyUnlockContinue? where !isUnlockedBreak(newState):
            nextPrompt = nil
        default:
            break
        }

        if nextPrompt == nil {
            if isAwaitingPostMeetingDecision(newState) {
                nextPrompt = .postMeetingDecision
            } else if shouldPresentEarlyUnlockPrompt(
                previousState: previousState,
                event: event,
                newState: newState
            ) {
                nextPrompt = .earlyUnlockContinue
            }
        }

        updatePrompt(to: nextPrompt)
    }

    private func updatePrompt(to nextPrompt: StatusItemPrompt?) {
        currentPrompt = nextPrompt
        prompt.setPrompt(nextPrompt)
    }

    private func handlePromptPassiveDismiss() {
        guard !isApplyingPromptAction else { return }

        switch currentPrompt {
        case .postMeetingDecision?:
            applyDecision(.takeBreak)
        case .earlyUnlockContinue?:
            updatePrompt(to: nil)
        case nil:
            break
        }
    }

    private func isUnlockedBreak(_ state: PomodoroState) -> Bool {
        if case .breakRunning(remaining: _, locked: false) = state {
            return true
        }

        return false
    }

    private func shouldPresentEarlyUnlockPrompt(
        previousState: PomodoroState,
        event: PomodoroEvent,
        newState: PomodoroState
    ) -> Bool {
        guard event == .screenUnlocked else { return false }
        guard case .breakRunning(remaining: _, locked: true) = previousState else { return false }
        guard case .breakRunning(remaining: _, locked: false) = newState else { return false }
        return true
    }

    private func shouldPostAutomaticWorkStartedNotification(
        previousState: PomodoroState,
        event: PomodoroEvent,
        newState: PomodoroState
    ) -> Bool {
        guard case .work = newState else { return false }

        switch (previousState, event) {
        case (.breakElapsedAwaitingUnlock, .screenUnlocked):
            return true
        case (.breakRunning(remaining: _, locked: false), .tick):
            return true
        default:
            return false
        }
    }
}
