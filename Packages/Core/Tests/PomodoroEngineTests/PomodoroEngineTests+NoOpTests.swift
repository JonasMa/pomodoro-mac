import XCTest
@testable import PomodoroEngine

extension PomodoroEngineTests {
    func test_idleState_ignoresUnrelatedEvents() {
        assertNoOp(state: .idle, event: .tick, workDuration: 4, breakDuration: 2)
        assertNoOp(state: .idle, event: .meetingActive(true), workDuration: 4, breakDuration: 2)
        assertNoOp(state: .idle, event: .screenUnlocked, workDuration: 4, breakDuration: 2)
    }

    func test_workState_ignoresUnrelatedEvents() {
        assertNoOp(state: .work(remaining: 3), event: .start, workDuration: 4, breakDuration: 2)
        assertNoOp(state: .work(remaining: 3), event: .meetingActive(false), workDuration: 4, breakDuration: 2)
        assertNoOp(state: .work(remaining: 3), event: .screenUnlocked, workDuration: 4, breakDuration: 2)
    }

    func test_awaitingMeetingEnd_ignoresUnrelatedEvents() {
        assertNoOp(state: .awaitingMeetingEnd, event: .tick, workDuration: 4, breakDuration: 2)
        assertNoOp(state: .awaitingMeetingEnd, event: .start, workDuration: 4, breakDuration: 2)
        assertNoOp(state: .awaitingMeetingEnd, event: .screenUnlocked, workDuration: 4, breakDuration: 2)
    }

    func test_breakRunning_ignoresUnrelatedEvents() {
        assertNoOp(state: .breakRunning(remaining: 2, locked: true), event: .start, workDuration: 4, breakDuration: 2)
        assertNoOp(state: .breakRunning(remaining: 2, locked: true), event: .meetingActive(false), workDuration: 4, breakDuration: 2)
        assertNoOp(state: .breakRunning(remaining: 2, locked: false), event: .screenUnlocked, workDuration: 4, breakDuration: 2)
    }

    func test_breakElapsedAwaitingUnlock_ignoresUnrelatedEvents() {
        assertNoOp(state: .breakElapsedAwaitingUnlock, event: .tick, workDuration: 4, breakDuration: 2)
        assertNoOp(state: .breakElapsedAwaitingUnlock, event: .meetingActive(true), workDuration: 4, breakDuration: 2)
        assertNoOp(state: .breakElapsedAwaitingUnlock, event: .start, workDuration: 4, breakDuration: 2)
    }

    // MARK: keep this exhaustive — when adding a PomodoroEvent case, extend `eventsExcludingPostMeetingDecision`.

    func test_awaitingPostMeetingDecision_isNoOpForEveryEventExceptPostMeetingDecision() {
        for event in eventsExcludingPostMeetingDecision {
            assertNoOp(state: .awaitingPostMeetingDecision, event: event, workDuration: 4, breakDuration: 2)
        }
    }
}

private extension PomodoroEngineTests {
    var eventsExcludingPostMeetingDecision: [PomodoroEvent] {
        [
            .start,
            .tick,
            .meetingActive(true),
            .meetingActive(false),
            .screenUnlocked
        ]
    }

    func assertNoOp(
        state: PomodoroState,
        event: PomodoroEvent,
        workDuration: Int,
        breakDuration: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        var engine = PomodoroEngine(
            workDuration: workDuration,
            shortBreakDuration: breakDuration,
            longBreakDuration: breakDuration
        )
        engine.forceState(state)

        let effects = engine.handle(event)

        XCTAssertEqual(engine.state, state, file: file, line: line)
        XCTAssertEqual(effects, [], file: file, line: line)
    }
}
