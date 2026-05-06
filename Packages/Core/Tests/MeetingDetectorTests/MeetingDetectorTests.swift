import XCTest
@testable import MeetingDetector

final class MeetingDetectorTests: XCTestCase {
    func testIsMeetingActive_reportsTrueWhenAnyDeviceIsRunning() {
        let detector = MeetingDetector(
            source: FakeCameraStateSource(states: [false, true, false]),
            scheduler: FakePollingScheduler()
        )

        XCTAssertTrue(detector.isMeetingActive)
    }

    func testIsMeetingActive_reportsFalseWhenNoDeviceIsRunning() {
        let detector = MeetingDetector(
            source: FakeCameraStateSource(states: [false, false]),
            scheduler: FakePollingScheduler()
        )

        XCTAssertFalse(detector.isMeetingActive)
    }

    func testPolling_emitsOnlyOnValueTransitions() {
        let source = FakeCameraStateSource(states: [false])
        let scheduler = FakePollingScheduler()
        let detector = MeetingDetector(source: source, scheduler: scheduler)
        var changes: [Bool] = []

        detector.startPolling(every: 2.0) { changes.append($0) }

        source.states = [false]
        scheduler.fire()
        source.states = [true]
        scheduler.fire()
        source.states = [true]
        scheduler.fire()
        source.states = [false]
        scheduler.fire()

        XCTAssertEqual(changes, [true, false])
    }

    func testConfiguredInterval_isPassedToScheduler() {
        let scheduler = FakePollingScheduler()
        let detector = MeetingDetector(
            source: FakeCameraStateSource(states: [false]),
            scheduler: scheduler
        )

        detector.startPolling(every: 2.0) { _ in }

        XCTAssertEqual(scheduler.intervals, [2.0])
    }

    func testStopPolling_haltsFurtherCallbacks() {
        let source = FakeCameraStateSource(states: [false])
        let scheduler = FakePollingScheduler()
        let detector = MeetingDetector(source: source, scheduler: scheduler)
        var changes: [Bool] = []

        detector.startPolling(every: 2.0) { changes.append($0) }
        detector.stopPolling()

        source.states = [true]
        scheduler.fire()

        XCTAssertEqual(changes, [])
        XCTAssertEqual(scheduler.cancelCount, 1)
    }
}

private final class FakeCameraStateSource: CameraStateSourcing {
    var states: [Bool]

    init(states: [Bool]) {
        self.states = states
    }

    var isMeetingActive: Bool {
        states.contains(true)
    }
}

private final class FakePollingScheduler: PollingScheduling {
    private(set) var intervals: [TimeInterval] = []
    private(set) var cancelCount = 0
    private var action: (() -> Void)?

    func schedule(
        every interval: TimeInterval,
        _ action: @escaping () -> Void
    ) -> any PollingHandle {
        intervals.append(interval)
        self.action = action
        return FakePollingHandle { [weak self] in
            self?.cancelCount += 1
            self?.action = nil
        }
    }

    func fire() {
        action?()
    }
}

private struct FakePollingHandle: PollingHandle {
    let onCancel: () -> Void

    func cancel() {
        onCancel()
    }
}
