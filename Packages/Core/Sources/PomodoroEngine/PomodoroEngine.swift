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
    public private(set) var workDuration: Int
    public private(set) var shortBreakDuration: Int
    public private(set) var longBreakDuration: Int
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

    public mutating func updateDurations(
        workDuration: Int,
        shortBreakDuration: Int,
        longBreakDuration: Int
    ) {
        self.workDuration = workDuration
        self.shortBreakDuration = shortBreakDuration
        self.longBreakDuration = longBreakDuration
    }

    public mutating func handle(_ event: PomodoroEvent) -> [PomodoroEffect] {
        switch event {
        case .start:
            return handleStart()
        case .tick:
            return handleTick()
        case let .meetingActive(active):
            return handleMeetingActive(active)
        case let .postMeetingDecision(decision):
            return handlePostMeetingDecision(decision)
        case .pause:
            return handlePause()
        case .resume:
            return handleResume()
        case .screenUnlocked:
            return handleScreenUnlocked()
        case .skip:
            return handleSkip()
        case .reset:
            return handleReset()
        }
    }

    private mutating func handleStart() -> [PomodoroEffect] {
        guard case .idle = state else { return [] }
        state = .work(remaining: workDuration)
        return []
    }

    private mutating func handleTick() -> [PomodoroEffect] {
        switch state {
        case let .work(remaining):
            return handleWorkTick(remaining: remaining)
        case let .breakRunning(remaining, locked):
            return handleBreakTick(remaining: remaining, locked: locked)
        default:
            return []
        }
    }

    private mutating func handleMeetingActive(_ active: Bool) -> [PomodoroEffect] {
        switch state {
        case .work(remaining: 0):
            return handleExpiredWorkMeeting(isActive: active)
        case .awaitingMeetingEnd:
            return handleAwaitingMeetingEnd(isActive: active)
        default:
            return []
        }
    }

    private mutating func handlePause() -> [PomodoroEffect] {
        switch state {
        case let .work(remaining):
            state = .paused(.work(remaining: remaining))
            return []
        case let .breakRunning(remaining, locked):
            state = .paused(.breakRunning(remaining: remaining, locked: locked))
            return []
        default:
            return []
        }
    }

    private mutating func handleResume() -> [PomodoroEffect] {
        switch state {
        case let .paused(.work(remaining)):
            state = .work(remaining: remaining)
            return []
        case let .paused(.breakRunning(remaining, locked)):
            state = .breakRunning(remaining: remaining, locked: locked)
            return []
        default:
            return []
        }
    }

    private mutating func handleScreenUnlocked() -> [PomodoroEffect] {
        switch state {
        case let .breakRunning(remaining, true):
            state = .breakRunning(remaining: remaining, locked: false)
            return []
        case .breakElapsedAwaitingUnlock:
            state = .work(remaining: workDuration)
            return []
        case let .paused(.breakRunning(remaining, true)):
            state = .paused(.breakRunning(remaining: remaining, locked: false))
            return []
        default:
            return []
        }
    }

    private mutating func handleSkip() -> [PomodoroEffect] {
        switch state {
        case .work:
            state = .work(remaining: 0)
            return []
        case .breakRunning:
            return handleBreakSkip()
        case .awaitingMeetingEnd:
            state = .awaitingPostMeetingDecision
            return []
        case .breakElapsedAwaitingUnlock:
            state = .work(remaining: workDuration)
            return []
        default:
            return []
        }
    }

    private mutating func handleReset() -> [PomodoroEffect] {
        guard case .idle = state else {
            state = .idle
            cyclePosition = 0
            return []
        }
        return []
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

    private mutating func handleBreakSkip() -> [PomodoroEffect] {
        cyclePosition = (cyclePosition + 1) % 4
        state = .work(remaining: workDuration)
        return []
    }

    private var nextBreakDuration: Int {
        cyclePosition + 1 == 4 ? longBreakDuration : shortBreakDuration
    }
}
