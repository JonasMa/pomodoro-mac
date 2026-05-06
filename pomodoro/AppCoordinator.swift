import Foundation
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

final class AppCoordinator {
    private let engine: any PomodoroEngineDriving
    private let menuBar: any MenuRendering
    private let screenLocker: any ScreenLocking
    private let notifier: any Notifying
    private let unlockObserver: any UnlockObserving
    private let tickScheduler: any TickScheduling
    private var isTicking = false

    init(
        engine: any PomodoroEngineDriving = EngineDriver(),
        menuBar: any MenuRendering = MenuBarController(),
        screenLocker: any ScreenLocking = SystemScreenLocker(),
        notifier: any Notifying = Notifier(),
        unlockObserver: any UnlockObserving = UnlockObserver(),
        tickScheduler: any TickScheduling = RunLoopTickScheduler()
    ) {
        self.engine = engine
        self.menuBar = menuBar
        self.screenLocker = screenLocker
        self.notifier = notifier
        self.unlockObserver = unlockObserver
        self.tickScheduler = tickScheduler

        menuBar.onStart = { [weak self] in
            self?.handle(.start)
        }
        unlockObserver.onUnlock = { [weak self] in
            self?.handle(.screenUnlocked)
        }

        notifier.requestAuthorization()
        menuBar.render(state: engine.state, cyclePosition: engine.cyclePosition)
        syncTimer()
    }

    deinit {
        tickScheduler.stop()
    }

    func handle(_ event: PomodoroEvent) {
        let effects = engine.handle(event)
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
        case .idle, .breakElapsedAwaitingUnlock:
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
}
