import Foundation
import PomodoroEngine
import XCTest

final class PomodoroEngineControlTests: XCTestCase {
    // MARK: Pause / Resume

    func test_pauseFromWork_capturesRemaining() {
        var engine = PomodoroEngine(workDuration: 10, shortBreakDuration: 2, longBreakDuration: 2)
        engine.forceState(.work(remaining: 7))

        let effects = engine.handle(.pause)

        XCTAssertEqual(engine.state, .paused(.work(remaining: 7)))
        XCTAssertEqual(effects, [])
    }

    func test_pauseFromBreakRunning_capturesRemainingAndLocked() {
        var engine = PomodoroEngine(workDuration: 4, shortBreakDuration: 5, longBreakDuration: 9)
        engine.forceState(.breakRunning(remaining: 3, locked: true))

        let effects = engine.handle(.pause)

        XCTAssertEqual(engine.state, .paused(.breakRunning(remaining: 3, locked: true)))
        XCTAssertEqual(effects, [])
    }

    func test_resumeFromPausedWork_restoresWork() {
        var engine = PomodoroEngine(workDuration: 10, shortBreakDuration: 2, longBreakDuration: 2)
        engine.forceState(.paused(.work(remaining: 7)))

        let effects = engine.handle(.resume)

        XCTAssertEqual(engine.state, .work(remaining: 7))
        XCTAssertEqual(effects, [])
    }

    func test_resumeFromPausedBreak_restoresBreakWithLockState() {
        var engine = PomodoroEngine(workDuration: 4, shortBreakDuration: 5, longBreakDuration: 9)
        engine.forceState(.paused(.breakRunning(remaining: 3, locked: false)))

        let effects = engine.handle(.resume)

        XCTAssertEqual(engine.state, .breakRunning(remaining: 3, locked: false))
        XCTAssertEqual(effects, [])
    }

    func test_tickWhilePaused_isNoop() {
        var engine = PomodoroEngine(workDuration: 10, shortBreakDuration: 2, longBreakDuration: 2)
        engine.forceState(.paused(.work(remaining: 7)))

        let effects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .paused(.work(remaining: 7)))
        XCTAssertEqual(effects, [])
    }

    func test_pauseFromIdle_isNoop() {
        assertNoOp(state: .idle, event: .pause, workDuration: 4, breakDuration: 2)
    }

    func test_pauseFromAwaitingMeetingEnd_isNoop() {
        assertNoOp(state: .awaitingMeetingEnd, event: .pause, workDuration: 4, breakDuration: 2)
    }

    func test_resumeFromWork_isNoop() {
        assertNoOp(state: .work(remaining: 3), event: .resume, workDuration: 4, breakDuration: 2)
    }

    func test_screenUnlockedDuringPausedLockedBreak_clearsLockedFlag() {
        var engine = PomodoroEngine(workDuration: 4, shortBreakDuration: 5, longBreakDuration: 9)
        engine.forceState(.paused(.breakRunning(remaining: 3, locked: true)))

        let effects = engine.handle(.screenUnlocked)

        XCTAssertEqual(engine.state, .paused(.breakRunning(remaining: 3, locked: false)))
        XCTAssertEqual(effects, [])
    }

    // MARK: Skip

    func test_skipFromWork_jumpsToWorkRemainingZero() {
        var engine = PomodoroEngine(workDuration: 10, shortBreakDuration: 2, longBreakDuration: 2)
        engine.forceState(.work(remaining: 7))

        let effects = engine.handle(.skip)

        XCTAssertEqual(engine.state, .work(remaining: 0))
        XCTAssertEqual(effects, [])
    }

    func test_skipFromBreakRunningLocked_transitionsToNextWorkAndAdvancesCycle() {
        var engine = PomodoroEngine(workDuration: 4, shortBreakDuration: 5, longBreakDuration: 9)
        engine.forceState(.breakRunning(remaining: 3, locked: true))
        let cycleBefore = engine.cyclePosition

        let effects = engine.handle(.skip)

        XCTAssertEqual(engine.state, .work(remaining: 4))
        XCTAssertEqual(engine.cyclePosition, (cycleBefore + 1) % 4)
        XCTAssertEqual(effects, [])
    }

    func test_skipFromBreakRunningUnlocked_transitionsToNextWorkAndAdvancesCycle() {
        var engine = PomodoroEngine(workDuration: 4, shortBreakDuration: 5, longBreakDuration: 9)
        engine.forceState(.breakRunning(remaining: 3, locked: false))
        let cycleBefore = engine.cyclePosition

        let effects = engine.handle(.skip)

        XCTAssertEqual(engine.state, .work(remaining: 4))
        XCTAssertEqual(engine.cyclePosition, (cycleBefore + 1) % 4)
        XCTAssertEqual(effects, [])
    }

    func test_skipFromAwaitingMeetingEnd_landsInAwaitingPostMeetingDecision() {
        var engine = PomodoroEngine(workDuration: 4, shortBreakDuration: 2, longBreakDuration: 2)
        engine.forceState(.awaitingMeetingEnd)

        let effects = engine.handle(.skip)

        XCTAssertEqual(engine.state, .awaitingPostMeetingDecision)
        XCTAssertEqual(effects, [])
    }

    func test_skipFromBreakElapsedAwaitingUnlock_landsInWork() {
        var engine = PomodoroEngine(workDuration: 4, shortBreakDuration: 2, longBreakDuration: 2)
        engine.forceState(.breakElapsedAwaitingUnlock)

        let effects = engine.handle(.skip)

        XCTAssertEqual(engine.state, .work(remaining: 4))
        XCTAssertEqual(effects, [])
    }

    func test_skipFromIdle_isNoop() {
        assertNoOp(state: .idle, event: .skip, workDuration: 4, breakDuration: 2)
    }

    func test_skipFromPaused_isNoop() {
        assertNoOp(state: .paused(.work(remaining: 3)), event: .skip, workDuration: 4, breakDuration: 2)
    }

    func test_skipFromAwaitingPostMeetingDecision_isNoop() {
        assertNoOp(state: .awaitingPostMeetingDecision, event: .skip, workDuration: 4, breakDuration: 2)
    }

    // MARK: Reset

    func test_resetFromIdle_isNoop() {
        var engine = PomodoroEngine(workDuration: 4, shortBreakDuration: 2, longBreakDuration: 2)

        let effects = engine.handle(.reset)

        XCTAssertEqual(engine.state, .idle)
        XCTAssertEqual(engine.cyclePosition, 0)
        XCTAssertEqual(effects, [])
    }

    func test_resetFromEachState_returnsToIdleAndZeroesCyclePosition() {
        let states: [PomodoroState] = [
            .work(remaining: 3),
            .awaitingMeetingEnd,
            .awaitingPostMeetingDecision,
            .breakRunning(remaining: 2, locked: true),
            .breakRunning(remaining: 2, locked: false),
            .breakElapsedAwaitingUnlock,
            .paused(.work(remaining: 3)),
            .paused(.breakRunning(remaining: 2, locked: true))
        ]

        for state in states {
            var engine = PomodoroEngine(workDuration: 4, shortBreakDuration: 2, longBreakDuration: 9)
            engine.forceState(state)

            let effects = engine.handle(.reset)

            XCTAssertEqual(engine.state, .idle, "reset from \(state) should return to idle")
            XCTAssertEqual(engine.cyclePosition, 0, "reset from \(state) should zero cyclePosition")
            XCTAssertEqual(effects, [], "reset from \(state) should emit no effects")
        }
    }
}

private extension PomodoroEngineControlTests {
    func assertNoOp(state: PomodoroState, event: PomodoroEvent, workDuration: Int, breakDuration: Int) {
        var engine = PomodoroEngine(workDuration: workDuration, shortBreakDuration: breakDuration, longBreakDuration: breakDuration)
        engine.forceState(state)

        let effects = engine.handle(event)

        XCTAssertEqual(engine.state, state)
        XCTAssertEqual(effects, [])
    }
}

private extension PomodoroEngine {
    mutating func forceState(_ state: PomodoroState) {
        switch state {
        case .idle:
            self = .init(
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
