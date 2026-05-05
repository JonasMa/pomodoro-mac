import AppKit
import PomodoroEngine

final class AppCoordinator {
    private var engine = PomodoroEngine()
    private let menuBar = MenuBarController()
    private var tickTimer: Timer?

    init() {
        menuBar.onStart = { [weak self] in self?.handle(.start) }
        menuBar.render(state: engine.state)
    }

    func handle(_ event: PomodoroEvent) {
        let effects = engine.handle(event)
        for effect in effects {
            apply(effect)
        }
        menuBar.render(state: engine.state)
        syncTimer()
    }

    private func apply(_ effect: PomodoroEffect) {
        switch effect {
        case .lockScreen:
            ScreenLocker.lockScreen()
        }
    }

    private func syncTimer() {
        let shouldRun: Bool
        switch engine.state {
        case .work: shouldRun = true
        case .idle, .done: shouldRun = false
        }

        if shouldRun, tickTimer == nil {
            let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
                self?.handle(.tick)
            }
            RunLoop.main.add(timer, forMode: .common)
            tickTimer = timer
        } else if !shouldRun, let timer = tickTimer {
            timer.invalidate()
            tickTimer = nil
        }
    }
}
