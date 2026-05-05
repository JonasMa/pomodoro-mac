import AppKit
import Foundation
import PomodoroEngine
import Testing
import UserNotifications
@testable import pomodoro

struct AppCoordinatorTests {
    @Test func screenUnlockedIsForwardedToEngine() {
        let engine = FakeEngine(initialState: .breakElapsedAwaitingUnlock) { event, _ in
            switch event {
            case .screenUnlocked:
                return (.work(remaining: 5), [])
            default:
                return (.breakElapsedAwaitingUnlock, [])
            }
        }
        let menu = FakeMenuBar()
        let screenLocker = FakeScreenLocker()
        let notifier = FakeNotifier()
        let unlockObserver = FakeUnlockObserver()
        let tickScheduler = FakeTickScheduler()

        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: menu,
            screenLocker: screenLocker,
            notifier: notifier,
            unlockObserver: unlockObserver,
            tickScheduler: tickScheduler
        )

        unlockObserver.emitUnlock()

        #expect(engine.handledEvents == [.screenUnlocked])
        #expect(menu.renderedStates == [.breakElapsedAwaitingUnlock, .work(remaining: 5)])
        #expect(tickScheduler.startCount == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func breakEndedEffectsCallNotifier() {
        let engine = FakeEngine(initialState: .breakRunning(remaining: 1, locked: true)) { event, _ in
            switch event {
            case .tick:
                return (.breakElapsedAwaitingUnlock, [.playBreakEndedSound, .postLockScreenNotification])
            default:
                return (.breakRunning(remaining: 1, locked: true), [])
            }
        }
        let menu = FakeMenuBar()
        let screenLocker = FakeScreenLocker()
        let notifier = FakeNotifier()
        let unlockObserver = FakeUnlockObserver()
        let tickScheduler = FakeTickScheduler()

        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: menu,
            screenLocker: screenLocker,
            notifier: notifier,
            unlockObserver: unlockObserver,
            tickScheduler: tickScheduler
        )
        coordinator.handle(.tick)

        #expect(notifier.playBreakEndedSoundCount == 1)
        #expect(notifier.postBreakEndedNotificationCount == 1)
        #expect(screenLocker.lockCount == 0)
        withExtendedLifetime(coordinator) {}
    }

    @Test func tickSchedulingStartsAndStopsForRelevantStates() {
        let engine = FakeEngine(initialState: .idle) { event, state in
            switch (state, event) {
            case (.idle, .start):
                return (.work(remaining: 2), [])
            case (.work(remaining: 2), .tick):
                return (.breakRunning(remaining: 1, locked: true), [.lockScreen])
            case (.breakRunning(remaining: 1, locked: true), .tick):
                return (.breakElapsedAwaitingUnlock, [.playBreakEndedSound, .postLockScreenNotification])
            case (.breakElapsedAwaitingUnlock, .screenUnlocked):
                return (.work(remaining: 2), [])
            default:
                return (state, [])
            }
        }
        let menu = FakeMenuBar()
        let screenLocker = FakeScreenLocker()
        let notifier = FakeNotifier()
        let unlockObserver = FakeUnlockObserver()
        let tickScheduler = FakeTickScheduler()

        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: menu,
            screenLocker: screenLocker,
            notifier: notifier,
            unlockObserver: unlockObserver,
            tickScheduler: tickScheduler
        )

        #expect(notifier.requestAuthorizationCount == 1)
        #expect(tickScheduler.startCount == 0)
        #expect(tickScheduler.stopCount == 0)

        coordinator.handle(.start)
        #expect(tickScheduler.startCount == 1)
        #expect(tickScheduler.stopCount == 0)

        coordinator.handle(.tick)
        #expect(tickScheduler.startCount == 1)
        #expect(tickScheduler.stopCount == 0)

        coordinator.handle(.tick)
        #expect(tickScheduler.startCount == 1)
        #expect(tickScheduler.stopCount == 1)

        unlockObserver.emitUnlock()
        #expect(tickScheduler.startCount == 2)
        #expect(tickScheduler.stopCount == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func breakStateStartsTickingOnInitialization() {
        let engine = FakeEngine(initialState: .breakRunning(remaining: 10, locked: true))
        let tickScheduler = FakeTickScheduler()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: tickScheduler
        )

        #expect(tickScheduler.startCount == 1)
        withExtendedLifetime(coordinator) {}
    }

    @MainActor @Test func notifierPromotesAppForFirstAuthorizationPrompt() {
        let center = FakeUserNotificationCenter(status: .notDetermined)
        let promptController = FakePromptController()
        let notifier = Notifier(
            notificationCenter: center,
            promptController: promptController,
            dispatchToMain: { work in work() }
        )

        notifier.requestAuthorization()

        center.finishNotificationSettingsLookup()
        center.finishAuthorizationRequest()

        #expect(center.requestAuthorizationCallCount == 1)
        #expect(promptController.prepareCount == 1)
        #expect(promptController.finishCount == 1)
    }

    @MainActor @Test func notifierSkipsAppPromotionWhenAuthorizationAlreadyDecided() {
        let center = FakeUserNotificationCenter(status: .authorized)
        let promptController = FakePromptController()
        let notifier = Notifier(
            notificationCenter: center,
            promptController: promptController,
            dispatchToMain: { work in work() }
        )

        notifier.requestAuthorization()

        center.finishNotificationSettingsLookup()
        center.finishAuthorizationRequest()

        #expect(center.requestAuthorizationCallCount == 1)
        #expect(promptController.prepareCount == 0)
        #expect(promptController.finishCount == 1)
    }

    @Test func notifierSchedulesTimeSensitiveBreakEndedNotification() {
        let center = FakeUserNotificationCenter(status: .authorized)
        let notifier = Notifier(
            notificationCenter: center,
            promptController: FakePromptController(),
            dispatchToMain: { work in work() }
        )

        notifier.postBreakEndedNotification()
        center.finishNotificationSettingsLookup()

        let request = center.addedRequests.last
        let trigger = request?.trigger as? UNTimeIntervalNotificationTrigger

        #expect(request?.content.interruptionLevel == .timeSensitive)
        #expect(request?.content.body == "Break over, unlock to start work.")
        #expect(trigger?.timeInterval == 1)
        #expect(request?.identifier == "break-ended")
    }

    @Test func unlockObserverFiresForWorkspaceActiveNotification() {
        let workspaceCenter = NotificationCenter()
        let distributedCenter = NotificationCenter()
        let observer = UnlockObserver(
            workspaceNotificationCenter: workspaceCenter,
            distributedNotificationCenter: distributedCenter
        )
        let callback = Counter()
        observer.onUnlock = {
            callback.increment()
        }

        workspaceCenter.post(name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)

        #expect(callback.value == 1)
        withExtendedLifetime(observer) {}
    }

    @Test func unlockObserverFiresForDistributedUnlockNotification() {
        let workspaceCenter = NotificationCenter()
        let distributedCenter = NotificationCenter()
        let observer = UnlockObserver(
            workspaceNotificationCenter: workspaceCenter,
            distributedNotificationCenter: distributedCenter
        )
        let callback = Counter()
        observer.onUnlock = {
            callback.increment()
        }

        distributedCenter.post(name: Notification.Name("com.apple.screenIsUnlocked"), object: nil)

        #expect(callback.value == 1)
        withExtendedLifetime(observer) {}
    }
}

private final class FakeEngine: PomodoroEngineDriving {
    var state: PomodoroState
    var handledEvents: [PomodoroEvent] = []
    private let transition: (PomodoroEvent, PomodoroState) -> (PomodoroState, [PomodoroEffect])

    init(
        initialState: PomodoroState,
        transition: @escaping (PomodoroEvent, PomodoroState) -> (PomodoroState, [PomodoroEffect]) = { _, state in
            (state, [])
        }
    ) {
        state = initialState
        self.transition = transition
    }

    func handle(_ event: PomodoroEvent) -> [PomodoroEffect] {
        handledEvents.append(event)
        let (nextState, effects) = transition(event, state)
        state = nextState
        return effects
    }
}

private final class FakeMenuBar: MenuRendering {
    var onStart: () -> Void = {}
    var renderedStates: [PomodoroState] = []

    func render(state: PomodoroState) {
        renderedStates.append(state)
    }
}

private final class FakeScreenLocker: ScreenLocking {
    private(set) var lockCount = 0

    func lockScreen() {
        lockCount += 1
    }
}

private final class FakeNotifier: Notifying {
    private(set) var requestAuthorizationCount = 0
    private(set) var playBreakEndedSoundCount = 0
    private(set) var postBreakEndedNotificationCount = 0

    func requestAuthorization() {
        requestAuthorizationCount += 1
    }

    func playBreakEndedSound() {
        playBreakEndedSoundCount += 1
    }

    func postBreakEndedNotification() {
        postBreakEndedNotificationCount += 1
    }
}

private final class FakeUnlockObserver: UnlockObserving {
    var onUnlock: (() -> Void)?

    func emitUnlock() {
        onUnlock?()
    }
}

private final class FakeTickScheduler: TickScheduling {
    private(set) var startCount = 0
    private(set) var stopCount = 0
    private(set) var onTick: (() -> Void)?

    func start(_ onTick: @escaping () -> Void) {
        startCount += 1
        self.onTick = onTick
    }

    func stop() {
        stopCount += 1
        onTick = nil
    }
}

private final class FakeUserNotificationCenter: UserNotificationCentering {
    private let status: UNAuthorizationStatus
    private var statusCompletion: ((UNAuthorizationStatus) -> Void)?
    private var notificationSettingsCompletion: ((NotificationSettingsSnapshot) -> Void)?
    private var authorizationCompletion: ((Bool, Error?) -> Void)?

    private(set) var requestAuthorizationCallCount = 0
    private(set) var addedRequests: [UNNotificationRequest] = []
    var delegate: UNUserNotificationCenterDelegate?

    init(status: UNAuthorizationStatus) {
        self.status = status
    }

    func authorizationStatus(_ completion: @escaping (UNAuthorizationStatus) -> Void) {
        statusCompletion = completion
    }

    func requestAuthorization(options: UNAuthorizationOptions, completion: @escaping (Bool, Error?) -> Void) {
        requestAuthorizationCallCount += 1
        authorizationCompletion = completion
    }

    func notificationSettings(_ completion: @escaping (NotificationSettingsSnapshot) -> Void) {
        notificationSettingsCompletion = completion
    }

    func add(_ request: UNNotificationRequest, withCompletionHandler completionHandler: ((Error?) -> Void)?) {
        addedRequests.append(request)
        completionHandler?(nil)
    }

    func finishStatusLookup() {
        statusCompletion?(status)
    }

    func finishAuthorizationRequest() {
        authorizationCompletion?(true, nil)
    }

    func finishNotificationSettingsLookup() {
        notificationSettingsCompletion?(
            NotificationSettingsSnapshot(
                authorizationStatus: status,
                alertSetting: .enabled,
                lockScreenSetting: .enabled,
                notificationCenterSetting: .enabled
            )
        )
    }
}

private final class FakePromptController: NotificationPromptControlling {
    private(set) var prepareCount = 0
    private(set) var finishCount = 0

    func prepareForPrompt() {
        prepareCount += 1
    }

    func finishPrompt() {
        finishCount += 1
    }
}

private final class Counter {
    private(set) var value = 0

    func increment() {
        value += 1
    }
}
