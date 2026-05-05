import XCTest
@testable import PomodoroEngine

final class PomodoroEngineTests: XCTestCase {
    func test_idleStart_transitionsToWork() {
        var engine = PomodoroEngine(workDuration: 3)

        let effects = engine.handle(.start)

        XCTAssertEqual(engine.state, .work(remaining: 3))
        XCTAssertEqual(effects, [])
    }

    func test_tickDecrementsRemaining() {
        var engine = PomodoroEngine(workDuration: 3)
        _ = engine.handle(.start)

        let effects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .work(remaining: 2))
        XCTAssertEqual(effects, [])
    }

    func test_tickFromOneEmitsLockAndDone() {
        var engine = PomodoroEngine(workDuration: 1)
        _ = engine.handle(.start)

        let effects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .done)
        XCTAssertEqual(effects, [.lockScreen])
    }

    func test_doneIsTerminal() {
        var engine = PomodoroEngine(workDuration: 1)
        _ = engine.handle(.start)
        _ = engine.handle(.tick)

        XCTAssertEqual(engine.state, .done)
        XCTAssertEqual(engine.handle(.tick), [])
        XCTAssertEqual(engine.state, .done)
        XCTAssertEqual(engine.handle(.start), [])
        XCTAssertEqual(engine.state, .done)
    }

    func test_startIsNoOpFromWork() {
        var engine = PomodoroEngine(workDuration: 5)
        _ = engine.handle(.start)
        _ = engine.handle(.tick)

        XCTAssertEqual(engine.state, .work(remaining: 4))

        let effects = engine.handle(.start)

        XCTAssertEqual(engine.state, .work(remaining: 4))
        XCTAssertEqual(effects, [])
    }

    func test_idleTickIsNoOp() {
        var engine = PomodoroEngine(workDuration: 5)

        let effects = engine.handle(.tick)

        XCTAssertEqual(engine.state, .idle)
        XCTAssertEqual(effects, [])
    }

    func test_fullCountdown_emitsLockOnFinalTick() {
        var engine = PomodoroEngine(workDuration: 3)
        _ = engine.handle(.start)

        XCTAssertEqual(engine.handle(.tick), [])
        XCTAssertEqual(engine.state, .work(remaining: 2))

        XCTAssertEqual(engine.handle(.tick), [])
        XCTAssertEqual(engine.state, .work(remaining: 1))

        XCTAssertEqual(engine.handle(.tick), [.lockScreen])
        XCTAssertEqual(engine.state, .done)
    }
}
