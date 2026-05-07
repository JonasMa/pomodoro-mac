import PomodoroEngine
import XCTest

extension PomodoroEngine {
    mutating func forceState(_ state: PomodoroState) {
        switch state {
        case .idle:
            self = PomodoroEngine(
                workDuration: workDuration,
                shortBreakDuration: shortBreakDuration,
                longBreakDuration: longBreakDuration
            )
        case let .work(remaining):
            self = forcedWork(remaining: remaining)
        case .awaitingMeetingEnd:
            self = forcedAwaitingMeetingEnd()
        case .awaitingPostMeetingDecision:
            self = forcedAwaitingPostMeetingDecision()
        case let .breakRunning(remaining, locked):
            self = forcedBreakRunning(remaining: remaining, locked: locked)
        case .breakElapsedAwaitingUnlock:
            self = forcedBreakElapsedAwaitingUnlock()
        case let .paused(snapshot):
            self = forcedPaused(snapshot)
        }
    }

    private func forcedPaused(_ snapshot: PausedSnapshot) -> PomodoroEngine {
        switch snapshot {
        case let .work(remaining):
            var engine = forcedWork(remaining: remaining)
            _ = engine.handle(.pause)
            return engine
        case let .breakRunning(remaining, locked):
            var engine = forcedBreakRunning(remaining: remaining, locked: locked)
            _ = engine.handle(.pause)
            return engine
        }
    }

    private func forcedWork(remaining: Int) -> PomodoroEngine {
        var engine = PomodoroEngine(
            workDuration: workDuration,
            shortBreakDuration: shortBreakDuration,
            longBreakDuration: longBreakDuration
        )
        _ = engine.handle(.start)
        if case let .work(current) = engine.state, current > remaining {
            for _ in stride(from: current, to: remaining, by: -1) {
                _ = engine.handle(.tick)
            }
        }
        return engine
    }

    private func forcedAwaitingMeetingEnd() -> PomodoroEngine {
        var engine = forcedWork(remaining: 0)
        _ = engine.handle(.meetingActive(true))
        return engine
    }

    private func forcedAwaitingPostMeetingDecision() -> PomodoroEngine {
        var engine = forcedAwaitingMeetingEnd()
        _ = engine.handle(.meetingActive(false))
        return engine
    }

    private func forcedBreakRunning(remaining: Int, locked: Bool) -> PomodoroEngine {
        var engine = forcedWork(remaining: 0)
        _ = engine.handle(.meetingActive(false))
        _ = engine.handle(.postMeetingDecision(.takeBreak))
        if !locked {
            _ = engine.handle(.screenUnlocked)
        }
        if case let .breakRunning(current, currentLocked) = engine.state, current > remaining {
            XCTAssertEqual(currentLocked, locked)
            for _ in stride(from: current, to: remaining, by: -1) {
                _ = engine.handle(.tick)
            }
        }
        return engine
    }

    private func forcedBreakElapsedAwaitingUnlock() -> PomodoroEngine {
        var engine = forcedWork(remaining: 0)
        _ = engine.handle(.meetingActive(false))
        _ = engine.handle(.postMeetingDecision(.takeBreak))
        while engine.state != .breakElapsedAwaitingUnlock {
            _ = engine.handle(.tick)
        }
        return engine
    }
}
