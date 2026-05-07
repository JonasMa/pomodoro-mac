import XCTest
@testable import PomodoroEngine

final class PomodoroEngineTests: XCTestCase {
    func test_idleStart_transitionsToWork() {
        var engine = PomodoroEngine(workDuration: 3, shortBreakDuration: 2, longBreakDuration: 2)

        let effects = engine.handle(.start)

        XCTAssertEqual(engine.state, .work(remaining: 3))
        XCTAssertEqual(effects, [])
    }

    func test_workCompletion_transitionsToExpiredWorkWithoutEffects() {
        var engine = PomodoroEngine(workDuration: 1, shortBreakDuration: 2, longBreakDuration: 2)
        _ = engine.handle(.start)

        let effects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .work(remaining: 0))
        XCTAssertEqual(effects, [])
    }

    func test_expiredWorkWithActiveMeeting_waitsWithoutLocking() {
        var engine = PomodoroEngine(workDuration: 1, shortBreakDuration: 2, longBreakDuration: 2)
        _ = engine.handle(.start)
        _ = engine.handle(.tick)

        let effects = engine.handle(.meetingActive(true))

        XCTAssertEqual(engine.state, .awaitingMeetingEnd)
        XCTAssertEqual(effects, [])
    }

    func test_expiredWorkWithoutMeeting_startsLockedBreakAndEmitsLock() {
        var engine = PomodoroEngine(workDuration: 1, shortBreakDuration: 2, longBreakDuration: 2)
        _ = engine.handle(.start)
        _ = engine.handle(.tick)

        let effects = engine.handle(.meetingActive(false))

        XCTAssertEqual(engine.state, .breakRunning(remaining: 2, locked: true))
        XCTAssertEqual(effects, [.lockScreen])
    }

    func test_meetingEnd_transitionsToAwaitingPostMeetingDecision() {
        var engine = PomodoroEngine(workDuration: 1, shortBreakDuration: 2, longBreakDuration: 2)
        _ = engine.handle(.start)
        _ = engine.handle(.tick)
        _ = engine.handle(.meetingActive(true))

        let effects = engine.handle(.meetingActive(false))

        XCTAssertEqual(engine.state, .awaitingPostMeetingDecision)
        XCTAssertEqual(effects, [])
    }

    func test_postMeetingDecisionTakeBreak_startsLockedShortBreakAtCycleZero() {
        var engine = PomodoroEngine(workDuration: 1, shortBreakDuration: 2, longBreakDuration: 9)
        _ = engine.handle(.start)
        _ = engine.handle(.tick)
        _ = engine.handle(.meetingActive(true))
        _ = engine.handle(.meetingActive(false))

        let effects = engine.handle(.postMeetingDecision(.takeBreak))

        XCTAssertEqual(engine.state, .breakRunning(remaining: 2, locked: true))
        XCTAssertEqual(engine.cyclePosition, 0)
        XCTAssertEqual(effects, [.lockScreen])
    }

    func test_postMeetingDecisionTakeBreak_startsLockedLongBreakAtCycleThree() {
        var engine = PomodoroEngine(workDuration: 1, shortBreakDuration: 2, longBreakDuration: 9)
        runFullCycle(&engine, breakDurationToExpect: 2)
        runFullCycle(&engine, breakDurationToExpect: 2)
        runFullCycle(&engine, breakDurationToExpect: 2)
        XCTAssertEqual(engine.cyclePosition, 3)

        _ = engine.handle(.tick)
        _ = engine.handle(.meetingActive(true))
        _ = engine.handle(.meetingActive(false))

        let effects = engine.handle(.postMeetingDecision(.takeBreak))

        XCTAssertEqual(engine.state, .breakRunning(remaining: 9, locked: true))
        XCTAssertEqual(engine.cyclePosition, 3)
        XCTAssertEqual(effects, [.lockScreen])
    }

    func test_postMeetingDecisionSkipToNextWork_startsWorkAndAdvancesCycle() {
        var engine = PomodoroEngine(workDuration: 4, shortBreakDuration: 2, longBreakDuration: 9)
        engine.forceState(.awaitingPostMeetingDecision)

        let effects = engine.handle(.postMeetingDecision(.skipToNextWork))

        XCTAssertEqual(engine.state, .work(remaining: 4))
        XCTAssertEqual(engine.cyclePosition, 1)
        XCTAssertEqual(effects, [])
    }

    func test_postMeetingDecisionSkipToNextWork_wrapsCycleAfterThree() {
        var engine = PomodoroEngine(workDuration: 1, shortBreakDuration: 2, longBreakDuration: 9)
        runFullCycle(&engine, breakDurationToExpect: 2)
        runFullCycle(&engine, breakDurationToExpect: 2)
        runFullCycle(&engine, breakDurationToExpect: 2)
        XCTAssertEqual(engine.cyclePosition, 3)

        _ = engine.handle(.tick)
        _ = engine.handle(.meetingActive(true))
        _ = engine.handle(.meetingActive(false))

        let effects = engine.handle(.postMeetingDecision(.skipToNextWork))

        XCTAssertEqual(engine.state, .work(remaining: 1))
        XCTAssertEqual(engine.cyclePosition, 0)
        XCTAssertEqual(effects, [])
    }

    func test_breakTick_decrementsRemaining() {
        var engine = PomodoroEngine(workDuration: 1, shortBreakDuration: 3, longBreakDuration: 3)
        _ = engine.handle(.start)
        _ = engine.handle(.tick)
        _ = engine.handle(.meetingActive(false))

        let effects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .breakRunning(remaining: 2, locked: true))
        XCTAssertEqual(effects, [])
    }

    func test_lockedBreakCompletion_emitsSoundAndNotificationAndWaitsForUnlock() {
        var engine = PomodoroEngine(workDuration: 1, shortBreakDuration: 1, longBreakDuration: 1)
        _ = engine.handle(.start)
        _ = engine.handle(.tick)
        _ = engine.handle(.meetingActive(false))

        let effects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .breakElapsedAwaitingUnlock)
        XCTAssertEqual(effects, [.playBreakEndedSound, .postLockScreenNotification])
    }

    func test_unlockFromBreakElapsedAwaitingUnlock_startsFreshWorkBlock() {
        var engine = PomodoroEngine(workDuration: 4, shortBreakDuration: 1, longBreakDuration: 1)
        runUntilBreakElapsedAwaitingUnlock(&engine)

        let effects = engine.handle(.screenUnlocked)

        XCTAssertEqual(engine.state, .work(remaining: 4))
        XCTAssertEqual(effects, [])
    }

    func test_unlockDuringBreak_marksBreakUnlockedWithoutStartingWorkEarly() {
        var engine = PomodoroEngine(workDuration: 1, shortBreakDuration: 3, longBreakDuration: 3)
        _ = engine.handle(.start)
        _ = engine.handle(.tick)
        _ = engine.handle(.meetingActive(false))

        let effects = engine.handle(.screenUnlocked)

        XCTAssertEqual(engine.state, .breakRunning(remaining: 3, locked: false))
        XCTAssertEqual(effects, [])
    }

    func test_breakCompletionWhileUnlocked_startsNextWorkBlockImmediately() {
        var engine = PomodoroEngine(workDuration: 4, shortBreakDuration: 1, longBreakDuration: 1)
        _ = engine.handle(.start)
        _ = engine.handle(.tick)
        _ = engine.handle(.tick)
        _ = engine.handle(.tick)
        _ = engine.handle(.tick)
        _ = engine.handle(.meetingActive(false))
        _ = engine.handle(.screenUnlocked)

        let effects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .work(remaining: 4))
        XCTAssertEqual(effects, [])
    }

    func test_cycleCounter_incrementsOnlyOnBreakCompletion() {
        var engine = PomodoroEngine(workDuration: 1, shortBreakDuration: 2, longBreakDuration: 9)
        _ = engine.handle(.start)

        let workEffects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .work(remaining: 0))
        XCTAssertEqual(engine.cyclePosition, 0)
        XCTAssertEqual(workEffects, [])

        let meetingEffects = engine.handle(.meetingActive(false))

        XCTAssertEqual(engine.state, .breakRunning(remaining: 2, locked: true))
        XCTAssertEqual(engine.cyclePosition, 0)
        XCTAssertEqual(meetingEffects, [.lockScreen])

        _ = engine.handle(.screenUnlocked)
        _ = engine.handle(.tick)
        XCTAssertEqual(engine.cyclePosition, 0)

        let breakEffects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .work(remaining: 1))
        XCTAssertEqual(engine.cyclePosition, 1)
        XCTAssertEqual(breakEffects, [])
    }

    func test_breaksOneTwoThree_useShortDuration() {
        var engine = PomodoroEngine(workDuration: 1, shortBreakDuration: 3, longBreakDuration: 9)

        runFullCycle(&engine, breakDurationToExpect: 3)
        runFullCycle(&engine, breakDurationToExpect: 3)
        runFullCycle(&engine, breakDurationToExpect: 3)
    }

    func test_fourthBreak_usesLongDuration() {
        var engine = PomodoroEngine(workDuration: 1, shortBreakDuration: 3, longBreakDuration: 9)

        runFullCycle(&engine, breakDurationToExpect: 3)
        runFullCycle(&engine, breakDurationToExpect: 3)
        runFullCycle(&engine, breakDurationToExpect: 3)

        let workEffects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .work(remaining: 0))
        XCTAssertEqual(workEffects, [])

        let meetingEffects = engine.handle(.meetingActive(false))

        XCTAssertEqual(engine.state, .breakRunning(remaining: 9, locked: true))
        XCTAssertEqual(engine.cyclePosition, 3)
        XCTAssertEqual(meetingEffects, [.lockScreen])
    }

    func test_cyclePositionResetsAfterFourthBreak() {
        var engine = PomodoroEngine(workDuration: 1, shortBreakDuration: 3, longBreakDuration: 9)

        runFullCycle(&engine, breakDurationToExpect: 3)
        runFullCycle(&engine, breakDurationToExpect: 3)
        runFullCycle(&engine, breakDurationToExpect: 3)

        _ = engine.handle(.tick)
        _ = engine.handle(.meetingActive(false))
        XCTAssertEqual(engine.state, .breakRunning(remaining: 9, locked: true))

        _ = engine.handle(.screenUnlocked)
        while case .breakRunning = engine.state {
            _ = engine.handle(.tick)
        }

        XCTAssertEqual(engine.state, .work(remaining: 1))
        XCTAssertEqual(engine.cyclePosition, 0)

        let workEffects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .work(remaining: 0))
        XCTAssertEqual(workEffects, [])

        let meetingEffects = engine.handle(.meetingActive(false))

        XCTAssertEqual(engine.state, .breakRunning(remaining: 3, locked: true))
        XCTAssertEqual(meetingEffects, [.lockScreen])
    }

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

    private var eventsExcludingPostMeetingDecision: [PomodoroEvent] {
        // Excludes .reset (which is universally non-no-op for non-idle states).
        [
            .start,
            .tick,
            .meetingActive(true),
            .meetingActive(false),
            .screenUnlocked,
            .pause,
            .resume,
            .skip
        ]
    }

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

private extension PomodoroEngineTests {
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

    func runFullCycle(
        _ engine: inout PomodoroEngine,
        breakDurationToExpect: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        if engine.state == .idle {
            _ = engine.handle(.start)
        }

        while case let .work(remaining) = engine.state, remaining > 0 {
            _ = engine.handle(.tick)
        }

        if case .work(remaining: 0) = engine.state {
            _ = engine.handle(.meetingActive(false))
        }

        XCTAssertEqual(
            engine.state,
            .breakRunning(remaining: breakDurationToExpect, locked: true),
            file: file,
            line: line
        )

        _ = engine.handle(.screenUnlocked)

        while case .breakRunning = engine.state {
            _ = engine.handle(.tick)
        }

        XCTAssertEqual(engine.state, .work(remaining: engine.workDuration), file: file, line: line)
    }

    func runUntilBreakElapsedAwaitingUnlock(_ engine: inout PomodoroEngine) {
        _ = engine.handle(.start)
        while case let .work(remaining) = engine.state, remaining > 0 {
            _ = engine.handle(.tick)
        }
        _ = engine.handle(.meetingActive(false))
        while engine.state != .breakElapsedAwaitingUnlock {
            _ = engine.handle(.tick)
        }
    }
}

private extension PomodoroEngine {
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
