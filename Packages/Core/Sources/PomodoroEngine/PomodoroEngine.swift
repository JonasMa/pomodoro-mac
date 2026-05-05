import Foundation

public enum PomodoroState: Equatable, Sendable {
    case idle
    case work(remaining: Int)
    case breakRunning(remaining: Int, locked: Bool)
    case breakElapsedAwaitingUnlock
}

public enum PomodoroEvent: Equatable, Sendable {
    case start
    case tick
    case screenUnlocked
}

public enum PomodoroEffect: Equatable, Sendable {
    case lockScreen
    case playBreakEndedSound
    case postLockScreenNotification
}

public struct PomodoroEngine: Sendable {
    public private(set) var state: PomodoroState
    public let workDuration: Int
    public let breakDuration: Int

    public init(workDuration: Int = 25 * 60, breakDuration: Int = 5 * 60) {
        self.workDuration = workDuration
        self.breakDuration = breakDuration
        state = .idle
    }

    public mutating func handle(_ event: PomodoroEvent) -> [PomodoroEffect] {
        switch (state, event) {
        case (.idle, .start):
            state = .work(remaining: workDuration)
            return []

        case let (.work(remaining), .tick):
            if remaining <= 1 {
                state = .breakRunning(remaining: breakDuration, locked: true)
                return [.lockScreen]
            }

            state = .work(remaining: remaining - 1)
            return []

        case let (.breakRunning(remaining, locked), .tick):
            if remaining <= 1 {
                if locked {
                    state = .breakElapsedAwaitingUnlock
                    return [.playBreakEndedSound, .postLockScreenNotification]
                }

                state = .work(remaining: workDuration)
                return []
            }

            state = .breakRunning(remaining: remaining - 1, locked: locked)
            return []

        case let (.breakRunning(remaining, true), .screenUnlocked):
            state = .breakRunning(remaining: remaining, locked: false)
            return []

        case (.breakElapsedAwaitingUnlock, .screenUnlocked):
            state = .work(remaining: workDuration)
            return []

        default:
            return []
        }
    }
}
