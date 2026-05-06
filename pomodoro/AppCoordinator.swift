import Foundation
import MeetingDetector
import PomodoroEngine

protocol PomodoroEngineDriving: AnyObject {
    var state: PomodoroState { get }
    var cyclePosition: Int { get }
    func handle(_ event: PomodoroEvent) -> [PomodoroEffect]
}

protocol MenuRendering: AnyObject {
    var onStart: () -> Void { get set }
    func render(state: PomodoroState, cyclePosition: Int)
}

protocol ScreenLocking {
    func lockScreen()
}

protocol Notifying {
    func requestAuthorization()
    func playBreakEndedSound()
    func postBreakEndedNotification()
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
    private let screenLocker: any ScreenLocking
    private let notifier: any Notifying
    private let unlockObserver: any UnlockObserving
    private let tickScheduler: any TickScheduling
    private let meetingDetector: any MeetingDetecting
    private var isTicking = false

    init(
        engine: any PomodoroEngineDriving = EngineDriver(),
        menuBar: any MenuRendering = MenuBarController(),
        screenLocker: any ScreenLocking = SystemScreenLocker(),
        notifier: any Notifying = Notifier(),
        unlockObserver: any UnlockObserving = UnlockObserver(),
        tickScheduler: any TickScheduling = RunLoopTickScheduler(),
        meetingDetector: any MeetingDetecting = SystemMeetingDetector()
    ) {
        self.engine = engine
        self.menuBar = menuBar
        self.screenLocker = screenLocker
        self.notifier = notifier
        self.unlockObserver = unlockObserver
        self.tickScheduler = tickScheduler
        self.meetingDetector = meetingDetector

        menuBar.onStart = { [weak self] in
            self?.handle(.start)
        }
        unlockObserver.onUnlock = { [weak self] in
            self?.handle(.screenUnlocked)
        }

        notifier.requestAuthorization()
        menuBar.render(state: engine.state, cyclePosition: engine.cyclePosition)
        syncMeetingPolling(from: nil, to: engine.state)
        syncTimer()
    }

    deinit {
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

        for effect in effects {
            apply(effect)
        }
        menuBar.render(state: engine.state, cyclePosition: engine.cyclePosition)
        syncTimer()
    }

    private func apply(_ effect: PomodoroEffect) {
        switch effect {
        case .lockScreen:
            screenLocker.lockScreen()
        case .playBreakEndedSound:
            notifier.playBreakEndedSound()
        case .postLockScreenNotification:
            notifier.postBreakEndedNotification()
        }
    }

    private func syncTimer() {
        let shouldRun = switch engine.state {
        case .work, .breakRunning:
            true
        case .idle, .awaitingMeetingEnd, .breakElapsedAwaitingUnlock:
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
}
