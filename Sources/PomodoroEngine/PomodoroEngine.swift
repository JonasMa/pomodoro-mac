public enum PomodoroState: Equatable {
    case idle
    case work(remaining: Int)
    case done
}

public enum PomodoroEvent: Equatable {
    case start
    case tick
}

public enum PomodoroEffect: Equatable {
    case lockScreen
}

public struct PomodoroEngine {
    public private(set) var state: PomodoroState
    public let workDuration: Int

    public init(workDuration: Int = 25 * 60) {
        self.workDuration = workDuration
        self.state = .idle
    }

    public mutating func handle(_ event: PomodoroEvent) -> [PomodoroEffect] {
        switch (state, event) {
        case (.idle, .start):
            state = .work(remaining: workDuration)
            return []

        case (.work(let remaining), .tick):
            if remaining <= 1 {
                state = .done
                return [.lockScreen]
            }
            state = .work(remaining: remaining - 1)
            return []

        default:
            return []
        }
    }
}
