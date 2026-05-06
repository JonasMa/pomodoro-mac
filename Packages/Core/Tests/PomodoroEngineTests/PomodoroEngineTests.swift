import XCTest
@testable import PomodoroEngine

final class PomodoroEngineTests: XCTestCase {
    func test_idleStart_transitionsToWork() {
        var engine = PomodoroEngine(workDuration: 3, breakDuration: 2)

        let effects = engine.handle(.start)

        XCTAssertEqual(engine.state, .work(remaining: 3))
        XCTAssertEqual(effects, [])
    }

    func test_workCompletion_startsLockedBreakAndEmitsLock() {
        var engine = PomodoroEngine(workDuration: 1, breakDuration: 2)
        _ = engine.handle(.start)

        let effects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .breakRunning(remaining: 2, locked: true))
        XCTAssertEqual(effects, [.lockScreen])
    }

    func test_breakTick_decrementsRemaining() {
        var engine = PomodoroEngine(workDuration: 1, breakDuration: 3)
        _ = engine.handle(.start)
        _ = engine.handle(.tick)

        let effects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .breakRunning(remaining: 2, locked: true))
        XCTAssertEqual(effects, [])
    }

    func test_lockedBreakCompletion_emitsSoundAndNotificationAndWaitsForUnlock() {
        var engine = PomodoroEngine(workDuration: 1, breakDuration: 1)
        _ = engine.handle(.start)
        _ = engine.handle(.tick)

        let effects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .breakElapsedAwaitingUnlock)
        XCTAssertEqual(effects, [.playBreakEndedSound, .postLockScreenNotification])
    }

    func test_unlockFromBreakElapsedAwaitingUnlock_startsFreshWorkBlock() {
        var engine = PomodoroEngine(workDuration: 4, breakDuration: 1)
        _ = engine.handle(.start)
        _ = engine.handle(.tick)
        _ = engine.handle(.tick)
        _ = engine.handle(.tick)
        _ = engine.handle(.tick)
        _ = engine.handle(.tick)

        let effects = engine.handle(.screenUnlocked)

        XCTAssertEqual(engine.state, .work(remaining: 4))
        XCTAssertEqual(effects, [])
    }

    func test_unlockDuringBreak_marksBreakUnlockedWithoutStartingWorkEarly() {
        var engine = PomodoroEngine(workDuration: 1, breakDuration: 3)
        _ = engine.handle(.start)
        _ = engine.handle(.tick)

        let effects = engine.handle(.screenUnlocked)

        XCTAssertEqual(engine.state, .breakRunning(remaining: 3, locked: false))
        XCTAssertEqual(effects, [])
    }

    func test_breakCompletionWhileUnlocked_startsNextWorkBlockImmediately() {
        var engine = PomodoroEngine(workDuration: 4, breakDuration: 1)
        _ = engine.handle(.start)
        _ = engine.handle(.tick)
        _ = engine.handle(.tick)
        _ = engine.handle(.tick)
        _ = engine.handle(.tick)
        _ = engine.handle(.screenUnlocked)

        let effects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .work(remaining: 4))
        XCTAssertEqual(effects, [])
    }

    func test_unrelatedEvents_areNoOpsInEachState() {
        assertNoOp(
            state: .idle,
            event: .tick,
            workDuration: 4,
            breakDuration: 2
        )
        assertNoOp(
            state: .idle,
            event: .screenUnlocked,
            workDuration: 4,
            breakDuration: 2
        )
        assertNoOp(
            state: .work(remaining: 3),
            event: .start,
            workDuration: 4,
            breakDuration: 2
        )
        assertNoOp(
            state: .work(remaining: 3),
            event: .screenUnlocked,
            workDuration: 4,
            breakDuration: 2
        )
        assertNoOp(
            state: .breakRunning(remaining: 2, locked: true),
            event: .start,
            workDuration: 4,
            breakDuration: 2
        )
        assertNoOp(
            state: .breakRunning(remaining: 2, locked: false),
            event: .screenUnlocked,
            workDuration: 4,
            breakDuration: 2
        )
        assertNoOp(
            state: .breakElapsedAwaitingUnlock,
            event: .tick,
            workDuration: 4,
            breakDuration: 2
        )
        assertNoOp(
            state: .breakElapsedAwaitingUnlock,
            event: .start,
            workDuration: 4,
            breakDuration: 2
        )
    }

    private func assertNoOp(
        state: PomodoroState,
        event: PomodoroEvent,
        workDuration: Int,
        breakDuration: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        var engine = PomodoroEngine(workDuration: workDuration, breakDuration: breakDuration)
        engine.forceState(state)

        let effects = engine.handle(event)

        XCTAssertEqual(engine.state, state, file: file, line: line)
        XCTAssertEqual(effects, [], file: file, line: line)
    }
}

private extension PomodoroEngine {
    mutating func forceState(_ state: PomodoroState) {
        switch state {
        case .idle:
            self = PomodoroEngine(workDuration: workDuration, breakDuration: breakDuration)
        case let .work(remaining):
            self = forcedWork(remaining: remaining)
        case let .breakRunning(remaining, locked):
            self = forcedBreakRunning(remaining: remaining, locked: locked)
        case .breakElapsedAwaitingUnlock:
            self = forcedBreakElapsedAwaitingUnlock()
        }
    }

    private func forcedWork(remaining: Int) -> PomodoroEngine {
        var engine = PomodoroEngine(workDuration: workDuration, breakDuration: breakDuration)
        _ = engine.handle(.start)
        if case let .work(current) = engine.state, current > remaining {
            for _ in stride(from: current, to: remaining, by: -1) {
                _ = engine.handle(.tick)
            }
        }
        return engine
    }

    private func forcedBreakRunning(remaining: Int, locked: Bool) -> PomodoroEngine {
        var engine = PomodoroEngine(workDuration: workDuration, breakDuration: breakDuration)
        _ = engine.handle(.start)
        while case .work = engine.state {
            _ = engine.handle(.tick)
        }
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
        var engine = PomodoroEngine(workDuration: workDuration, breakDuration: breakDuration)
        _ = engine.handle(.start)
        while engine.state != .breakElapsedAwaitingUnlock {
            _ = engine.handle(.tick)
        }
        return engine
    }
}
