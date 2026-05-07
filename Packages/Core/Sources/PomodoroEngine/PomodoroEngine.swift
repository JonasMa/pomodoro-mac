import Foundation

public enum PausedSnapshot: Equatable, Sendable {
    case work(remaining: Int)
    case breakRunning(remaining: Int, locked: Bool)
}

public enum PomodoroState: Equatable, Sendable {
    case idle
    case work(remaining: Int)
    case awaitingMeetingEnd
    case awaitingPostMeetingDecision
    case breakRunning(remaining: Int, locked: Bool)
    case breakElapsedAwaitingUnlock
    case paused(PausedSnapshot)
}

public enum PostMeetingDecision: Equatable, Sendable {
    case takeBreak
    case skipToNextWork
}

public enum PomodoroEvent: Equatable, Sendable {
    case start
    case tick
    case meetingActive(Bool)
    case screenUnlocked
    case postMeetingDecision(PostMeetingDecision)
    case pause
    case resume
    case skip
    case reset
}

public enum PomodoroEffect: Equatable, Sendable {
    case lockScreen
    case playBreakEndedSound
    case postLockScreenNotification
}

public struct PomodoroEngine: Sendable {
    public private(set) var state: PomodoroState
    public let workDuration: Int
    public let shortBreakDuration: Int
    public let longBreakDuration: Int
    public private(set) var cyclePosition: Int = 0

    public init(
        workDuration: Int = 25 * 60,
        shortBreakDuration: Int = 5 * 60,
        longBreakDuration: Int = 15 * 60
    ) {
        self.workDuration = workDuration
        self.shortBreakDuration = shortBreakDuration
        self.longBreakDuration = longBreakDuration
        state = .idle
    }

    public mutating func handle(_ event: PomodoroEvent) -> [PomodoroEffect] {
        switch (state, event) {
        case (.idle, .start):
            state = .work(remaining: workDuration)
            return []

        case let (.work(remaining), .tick):
            return handleWorkTick(remaining: remaining)

        case let (.work(remaining: 0), .meetingActive(active)):
            return handleExpiredWorkMeeting(isActive: active)

        case let (.awaitingMeetingEnd, .meetingActive(active)):
            return handleAwaitingMeetingEnd(isActive: active)

        case let (.awaitingPostMeetingDecision, .postMeetingDecision(decision)):
            return handlePostMeetingDecision(decision)

        case let (.breakRunning(remaining, locked), .tick):
            return handleBreakTick(remaining: remaining, locked: locked)

        case let (.breakRunning(remaining, true), .screenUnlocked):
            state = .breakRunning(remaining: remaining, locked: false)
            return []

        case (.breakElapsedAwaitingUnlock, .screenUnlocked):
            state = .work(remaining: workDuration)
            return []

        case let (.work(remaining), .pause):
            state = .paused(.work(remaining: remaining))
            return []

        case let (.breakRunning(remaining, locked), .pause):
            state = .paused(.breakRunning(remaining: remaining, locked: locked))
            return []

        case let (.paused(.work(remaining)), .resume):
            state = .work(remaining: remaining)
            return []

        case let (.paused(.breakRunning(remaining, locked)), .resume):
            state = .breakRunning(remaining: remaining, locked: locked)
            return []

        case let (.paused(.breakRunning(remaining, true)), .screenUnlocked):
            state = .paused(.breakRunning(remaining: remaining, locked: false))
            return []

        case (.work, .skip):
            state = .work(remaining: 0)
            return []

        case (.breakRunning, .skip):
            cyclePosition = (cyclePosition + 1) % 4
            state = .work(remaining: workDuration)
            return []

        case (.awaitingMeetingEnd, .skip):
            state = .awaitingPostMeetingDecision
            return []

        case (.breakElapsedAwaitingUnlock, .skip):
            state = .work(remaining: workDuration)
            return []

        case (.idle, .reset):
            return []

        // Reset returns to idle from any non-idle state. Note: cannot unlock
        // the screen — macOS has no public unlock API, so if reset fires while
        // the screen is locked the user must still type their password.
        case (_, .reset):
            state = .idle
            cyclePosition = 0
            return []

        default:
            return []
        }
    }

    private mutating func handleWorkTick(remaining: Int) -> [PomodoroEffect] {
        guard remaining > 0 else {
            return []
        }

        if remaining == 1 {
            state = .work(remaining: 0)
            return []
        }

        state = .work(remaining: remaining - 1)
        return []
    }

    private mutating func handleExpiredWorkMeeting(isActive: Bool) -> [PomodoroEffect] {
        if isActive {
            state = .awaitingMeetingEnd
            return []
        }

        state = .breakRunning(remaining: nextBreakDuration, locked: true)
        return [.lockScreen]
    }

    private mutating func handleAwaitingMeetingEnd(isActive: Bool) -> [PomodoroEffect] {
        if isActive {
            return []
        }

        state = .awaitingPostMeetingDecision
        return []
    }

    private mutating func handlePostMeetingDecision(_ decision: PostMeetingDecision) -> [PomodoroEffect] {
        switch decision {
        case .takeBreak:
            state = .breakRunning(remaining: nextBreakDuration, locked: true)
            return [.lockScreen]
        case .skipToNextWork:
            cyclePosition = (cyclePosition + 1) % 4
            state = .work(remaining: workDuration)
            return []
        }
    }

    private mutating func handleBreakTick(remaining: Int, locked: Bool) -> [PomodoroEffect] {
        if remaining <= 1 {
            cyclePosition = (cyclePosition + 1) % 4
            if locked {
                state = .breakElapsedAwaitingUnlock
                return [.playBreakEndedSound, .postLockScreenNotification]
            }

            state = .work(remaining: workDuration)
            return []
        }

        state = .breakRunning(remaining: remaining - 1, locked: locked)
        return []
    }

    private var nextBreakDuration: Int {
        cyclePosition + 1 == 4 ? longBreakDuration : shortBreakDuration
    }
}
