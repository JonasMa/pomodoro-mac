import AppKit
import Foundation
import PomodoroEngine
import Testing
import UserNotifications
@testable import pomodoro

@MainActor struct AppCoordinatorTests {
    @Test func screenUnlockedIsForwardedToEngine() {
        let engine = FakeEngine(initialState: .breakElapsedAwaitingUnlock) { event, _, cyclePosition in
            switch event {
            case .screenUnlocked:
                return (.work(remaining: 5), cyclePosition, [])
            default:
                return (.breakElapsedAwaitingUnlock, cyclePosition, [])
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
            prompt: FakePrompt(),
            screenLocker: screenLocker,
            notifier: notifier,
            unlockObserver: unlockObserver,
            tickScheduler: tickScheduler
        )

        unlockObserver.emitUnlock()

        #expect(engine.handledEvents == [.screenUnlocked])
        #expect(menu.renderedStates == [.breakElapsedAwaitingUnlock, .work(remaining: 5)])
        #expect(menu.renderedCyclePositions == [0, 0])
        #expect(tickScheduler.startCount == 1)
        #expect(notifier.postWorkStartedNotificationCount == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func breakEndedEffectsCallNotifier() {
        let engine = FakeEngine(initialState: .breakRunning(remaining: 1, locked: true)) { event, _, cyclePosition in
            switch event {
            case .tick:
                return (.breakElapsedAwaitingUnlock, cyclePosition, [.playBreakEndedSound, .postLockScreenNotification])
            default:
                return (.breakRunning(remaining: 1, locked: true), cyclePosition, [])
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
            prompt: FakePrompt(),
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

    @Test func breakEndedSoundEffect_isSuppressedWhenPreferencesSoundDisabled() {
        let engine = FakeEngine(initialState: .breakRunning(remaining: 1, locked: true)) { event, _, cyclePosition in
            switch event {
            case .tick:
                return (.breakElapsedAwaitingUnlock, cyclePosition, [.playBreakEndedSound, .postLockScreenNotification])
            default:
                return (.breakRunning(remaining: 1, locked: true), cyclePosition, [])
            }
        }
        let notifier = FakeNotifier()
        let preferencesStore = FakePreferencesStore(soundEnabled: false)
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: FakePrompt(),
            screenLocker: FakeScreenLocker(),
            notifier: notifier,
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler(),
            preferencesStore: preferencesStore
        )

        coordinator.handle(.tick)

        #expect(notifier.playBreakEndedSoundCount == 0)
        #expect(notifier.postBreakEndedNotificationCount == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func breakEndedSoundEffect_firesWhenPreferencesSoundEnabled() {
        let engine = FakeEngine(initialState: .breakRunning(remaining: 1, locked: true)) { event, _, cyclePosition in
            switch event {
            case .tick:
                return (.breakElapsedAwaitingUnlock, cyclePosition, [.playBreakEndedSound, .postLockScreenNotification])
            default:
                return (.breakRunning(remaining: 1, locked: true), cyclePosition, [])
            }
        }
        let notifier = FakeNotifier()
        let preferencesStore = FakePreferencesStore(soundEnabled: true)
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: FakePrompt(),
            screenLocker: FakeScreenLocker(),
            notifier: notifier,
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler(),
            preferencesStore: preferencesStore
        )

        coordinator.handle(.tick)

        #expect(notifier.playBreakEndedSoundCount == 1)
        #expect(notifier.postBreakEndedNotificationCount == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func preferenceChanges_updateEngineDurations() {
        let engine = FakeEngine(initialState: .idle)
        let preferencesStore = FakePreferencesStore(
            workDuration: 60,
            shortBreakDuration: 120,
            longBreakDuration: 180
        )
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: FakePrompt(),
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler(),
            preferencesStore: preferencesStore
        )

        #expect(engine.updatedDurations == [DurationUpdate(work: 60, shortBreak: 120, longBreak: 180)])

        preferencesStore.workDuration = 240
        preferencesStore.shortBreakDuration = 300
        preferencesStore.longBreakDuration = 360

        #expect(engine.updatedDurations.last == DurationUpdate(work: 240, shortBreak: 300, longBreak: 360))
        withExtendedLifetime(coordinator) {}
    }

    @Test func expiredWorkQueriesMeetingDetectorBeforeRenderOrLock() {
        let engine = FakeEngine(initialState: .work(remaining: 1)) { event, state, cyclePosition in
            switch (state, event) {
            case (.work(remaining: 1), .tick):
                return (.work(remaining: 0), cyclePosition, [])
            case (.work(remaining: 0), .meetingActive(false)):
                return (.breakRunning(remaining: 2, locked: true), cyclePosition, [.lockScreen])
            default:
                return (state, cyclePosition, [])
            }
        }
        let eventLog = EventLog()
        let menu = FakeMenuBar()
        menu.onRender = { _ in eventLog.append("render") }
        let screenLocker = FakeScreenLocker()
        screenLocker.onLock = { eventLog.append("lock") }
        let meetingDetector = FakeMeetingDetector(isMeetingActiveValue: false)
        meetingDetector.onQuery = { eventLog.append("query") }
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: menu,
            prompt: FakePrompt(),
            screenLocker: screenLocker,
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler(),
            meetingDetector: meetingDetector
        )

        eventLog.reset()
        coordinator.handle(.tick)

        #expect(engine.handledEvents == [.tick, .meetingActive(false)])
        #expect(eventLog.values == ["query", "lock", "render"])
        withExtendedLifetime(coordinator) {}
    }

    @Test func activeMeetingAtExpiry_doesNotLockAndStartsPolling() {
        let engine = FakeEngine(initialState: .work(remaining: 1)) { event, state, cyclePosition in
            switch (state, event) {
            case (.work(remaining: 1), .tick):
                return (.work(remaining: 0), cyclePosition, [])
            case (.work(remaining: 0), .meetingActive(true)):
                return (.awaitingMeetingEnd, cyclePosition, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let screenLocker = FakeScreenLocker()
        let tickScheduler = FakeTickScheduler()
        let meetingDetector = FakeMeetingDetector(isMeetingActiveValue: true)
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: FakePrompt(),
            screenLocker: screenLocker,
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: tickScheduler,
            meetingDetector: meetingDetector
        )

        coordinator.handle(.tick)

        #expect(engine.handledEvents == [.tick, .meetingActive(true)])
        #expect(screenLocker.lockCount == 0)
        #expect(meetingDetector.startPollingCount == 1)
        #expect(meetingDetector.lastPollingInterval == 2.0)
        #expect(tickScheduler.stopCount == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func pollingCallbackToFalse_showsPromptStopsPollingNoTick() {
        let engine = FakeEngine(initialState: .awaitingMeetingEnd) { event, state, cyclePosition in
            switch (state, event) {
            case (.awaitingMeetingEnd, .meetingActive(false)):
                return (.awaitingPostMeetingDecision, cyclePosition, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let tickScheduler = FakeTickScheduler()
        let meetingDetector = FakeMeetingDetector(isMeetingActiveValue: true)
        let prompt = FakePrompt()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: prompt,
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: tickScheduler,
            meetingDetector: meetingDetector
        )

        #expect(meetingDetector.startPollingCount == 1)
        #expect(tickScheduler.startCount == 0)

        meetingDetector.emitChange(false)

        #expect(engine.handledEvents == [.meetingActive(false)])
        #expect(meetingDetector.stopPollingCount == 1)
        #expect(tickScheduler.startCount == 0)
        #expect(prompt.setPromptCalls.contains { $0 == .postMeetingDecision })
        withExtendedLifetime(coordinator) {}
    }

    @Test func takeBreakCallback_forwardsEventStartsTickingAndLocks() {
        let engine = FakeEngine(initialState: .awaitingPostMeetingDecision) { event, state, cyclePosition in
            switch (state, event) {
            case (.awaitingPostMeetingDecision, .postMeetingDecision(.takeBreak)):
                return (.breakRunning(remaining: 2, locked: true), cyclePosition, [.lockScreen])
            default:
                return (state, cyclePosition, [])
            }
        }
        let tickScheduler = FakeTickScheduler()
        let screenLocker = FakeScreenLocker()
        let prompt = FakePrompt()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: prompt,
            screenLocker: screenLocker,
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: tickScheduler
        )

        prompt.onTakeBreak()

        #expect(engine.handledEvents == [.postMeetingDecision(.takeBreak)])
        #expect(tickScheduler.startCount == 1)
        #expect(screenLocker.lockCount == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func skipToNextWorkCallback_forwardsEventAndAdvancesCycle() {
        let engine = FakeEngine(initialState: .awaitingPostMeetingDecision) { event, state, cyclePosition in
            switch (state, event) {
            case (.awaitingPostMeetingDecision, .postMeetingDecision(.skipToNextWork)):
                return (.work(remaining: 5), cyclePosition + 1, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let menu = FakeMenuBar()
        let prompt = FakePrompt()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: menu,
            prompt: prompt,
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler()
        )

        prompt.onSkipToNextWork()

        #expect(engine.handledEvents == [.postMeetingDecision(.skipToNextWork)])
        #expect(menu.renderedCyclePositions.last == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func passivePopoverDismissal_appliesTakeBreakDefault() {
        let engine = FakeEngine(initialState: .awaitingPostMeetingDecision) { event, state, cyclePosition in
            switch (state, event) {
            case (.awaitingPostMeetingDecision, .postMeetingDecision(.takeBreak)):
                return (.breakRunning(remaining: 2, locked: false), cyclePosition, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let prompt = FakePrompt()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: prompt,
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler()
        )

        prompt.onPassiveDismiss()

        #expect(engine.handledEvents == [.postMeetingDecision(.takeBreak)])
        withExtendedLifetime(coordinator) {}
    }

    @Test func buttonClickFollowedByPopoverDidClose_producesExactlyOneEngineEvent() {
        let engine = FakeEngine(initialState: .awaitingPostMeetingDecision) { event, state, cyclePosition in
            switch (state, event) {
            case (.awaitingPostMeetingDecision, .postMeetingDecision(.skipToNextWork)):
                return (.work(remaining: 5), cyclePosition + 1, [])
            case (.awaitingPostMeetingDecision, .postMeetingDecision(.takeBreak)):
                return (.breakRunning(remaining: 2, locked: false), cyclePosition, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let prompt = FakePrompt()
        prompt.simulatePassiveDismissOnButtonAction = true
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: prompt,
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler()
        )

        prompt.onSkipToNextWork()

        #expect(engine.handledEvents == [.postMeetingDecision(.skipToNextWork)])
        withExtendedLifetime(coordinator) {}
    }

    @Test func promptDismissesOnPresent_appliesTakeBreakAndExitsDecisionState() {
        let engine = FakeEngine(initialState: .awaitingPostMeetingDecision) { event, state, cyclePosition in
            switch (state, event) {
            case (.awaitingPostMeetingDecision, .postMeetingDecision(.takeBreak)):
                return (.breakRunning(remaining: 2, locked: false), cyclePosition, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let prompt = ImmediatelyDismissingPrompt()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: prompt,
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler()
        )

        #expect(engine.handledEvents == [.postMeetingDecision(.takeBreak)])
        #expect(engine.state == .breakRunning(remaining: 2, locked: false))
        withExtendedLifetime(coordinator) {}
    }

    @Test func consecutiveHandlesInDecisionState_doNotReshowAlreadyVisiblePopover() {
        let engine = FakeEngine(initialState: .awaitingPostMeetingDecision) { _, state, cyclePosition in
            (state, cyclePosition, [])
        }
        let prompt = FakePrompt()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: prompt,
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler()
        )

        coordinator.handle(.tick)
        coordinator.handle(.tick)

        #expect(prompt.setPromptCalls == [.some(.postMeetingDecision), .some(.postMeetingDecision), .some(.postMeetingDecision)])
        #expect(prompt.maxConcurrentShown == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func inactiveMeetingAtExpiry_locksExactlyOnce() {
        let engine = FakeEngine(initialState: .work(remaining: 1)) { event, state, cyclePosition in
            switch (state, event) {
            case (.work(remaining: 1), .tick):
                return (.work(remaining: 0), cyclePosition, [])
            case (.work(remaining: 0), .meetingActive(false)):
                return (.breakRunning(remaining: 2, locked: true), cyclePosition, [.lockScreen])
            default:
                return (state, cyclePosition, [])
            }
        }
        let screenLocker = FakeScreenLocker()
        let meetingDetector = FakeMeetingDetector(isMeetingActiveValue: false)
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: FakePrompt(),
            screenLocker: screenLocker,
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler(),
            meetingDetector: meetingDetector
        )

        coordinator.handle(.tick)

        #expect(screenLocker.lockCount == 1)
        #expect(meetingDetector.startPollingCount == 0)
        withExtendedLifetime(coordinator) {}
    }

    @Test func tickSchedulingStartsAndStopsForRelevantStates() {
        let engine = FakeEngine(initialState: .idle) { event, state, cyclePosition in
            switch (state, event) {
            case (.idle, .start):
                return (.work(remaining: 2), cyclePosition, [])
            case (.work(remaining: 2), .tick):
                return (.breakRunning(remaining: 1, locked: true), cyclePosition, [.lockScreen])
            case (.breakRunning(remaining: 1, locked: true), .tick):
                return (.breakElapsedAwaitingUnlock, cyclePosition + 1, [.playBreakEndedSound, .postLockScreenNotification])
            case (.breakElapsedAwaitingUnlock, .screenUnlocked):
                return (.work(remaining: 2), cyclePosition, [])
            default:
                return (state, cyclePosition, [])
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
            prompt: FakePrompt(),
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

    @Test func cyclePositionIsForwardedToMenuRendering() {
        let engine = FakeEngine(initialState: .breakRunning(remaining: 1, locked: true)) { event, _, cyclePosition in
            switch event {
            case .tick:
                return (.breakElapsedAwaitingUnlock, cyclePosition + 1, [])
            default:
                return (.breakRunning(remaining: 1, locked: true), cyclePosition, [])
            }
        }
        let menu = FakeMenuBar()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: menu,
            prompt: FakePrompt(),
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler()
        )

        coordinator.handle(.tick)

        #expect(menu.renderedStates.last == .breakElapsedAwaitingUnlock)
        #expect(menu.renderedCyclePositions.last == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func awaitingMeetingEndDoesNotStartTickTimer() {
        let engine = FakeEngine(initialState: .awaitingMeetingEnd)
        let tickScheduler = FakeTickScheduler()
        let meetingDetector = FakeMeetingDetector(isMeetingActiveValue: true)
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: FakePrompt(),
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: tickScheduler,
            meetingDetector: meetingDetector
        )

        #expect(tickScheduler.startCount == 0)
        #expect(meetingDetector.startPollingCount == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func breakStateStartsTickingOnInitialization() {
        let engine = FakeEngine(initialState: .breakRunning(remaining: 10, locked: true))
        let tickScheduler = FakeTickScheduler()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: FakePrompt(),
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

    @Test func notifierSchedulesAutomaticWorkStartedNotification() {
        let center = FakeUserNotificationCenter(status: .authorized)
        let notifier = Notifier(
            notificationCenter: center,
            promptController: FakePromptController(),
            dispatchToMain: { work in work() }
        )

        notifier.postWorkStartedNotification()

        let request = center.addedRequests.last
        let trigger = request?.trigger as? UNTimeIntervalNotificationTrigger

        #expect(request?.identifier == "work-started")
        #expect(request?.content.body == "Break finished. Work resumed automatically.")
        #expect(request?.content.interruptionLevel == .active)
        #expect(trigger?.timeInterval == 1)
    }

    @Test func notifierPostsLockedBreakStartedNotificationWithEndTime() {
        let center = FakeUserNotificationCenter(status: .authorized)
        let notifier = Notifier(
            notificationCenter: center,
            promptController: FakePromptController(),
            dispatchToMain: { work in work() }
        )

        notifier.postLockedBreakStartedNotification(durationSeconds: 300)

        let request = center.addedRequests.last
        let trigger = request?.trigger as? UNTimeIntervalNotificationTrigger

        #expect(request?.identifier == "break-started")
        #expect(request?.content.body == "Break for 5 minutes.")
        #expect(request?.content.interruptionLevel == .timeSensitive)
        #expect(trigger?.timeInterval == 1)
    }

    @Test func pauseStopsTicker() {
        let engine = FakeEngine(initialState: .work(remaining: 10)) { event, state, cyclePosition in
            switch (state, event) {
            case let (.work(remaining), .pause):
                return (.paused(.work(remaining: remaining)), cyclePosition, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let tickScheduler = FakeTickScheduler()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: FakePrompt(),
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: tickScheduler
        )

        #expect(tickScheduler.startCount == 1)
        coordinator.handle(.pause)

        #expect(tickScheduler.stopCount == 1)
        #expect(tickScheduler.startCount == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func resumeRestartsTicker() {
        let engine = FakeEngine(initialState: .paused(.work(remaining: 5))) { event, state, cyclePosition in
            switch (state, event) {
            case let (.paused(.work(remaining)), .resume):
                return (.work(remaining: remaining), cyclePosition, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let tickScheduler = FakeTickScheduler()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: FakePrompt(),
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: tickScheduler
        )

        #expect(tickScheduler.startCount == 0)
        coordinator.handle(.resume)

        #expect(tickScheduler.startCount == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func resetCancelsPendingBreakEndedNotification() {
        let engine = FakeEngine(initialState: .breakElapsedAwaitingUnlock) { event, state, cyclePosition in
            switch (state, event) {
            case (.breakElapsedAwaitingUnlock, .reset):
                return (.idle, 0, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let notifier = FakeNotifier()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: FakePrompt(),
            screenLocker: FakeScreenLocker(),
            notifier: notifier,
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler()
        )

        coordinator.handle(.reset)

        #expect(notifier.cancelBreakEndedNotificationCount == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func skipFromBreakElapsedAwaitingUnlock_cancelsBreakEndedNotification() {
        let engine = FakeEngine(initialState: .breakElapsedAwaitingUnlock) { event, state, cyclePosition in
            switch (state, event) {
            case (.breakElapsedAwaitingUnlock, .skip):
                return (.work(remaining: 5), cyclePosition, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let notifier = FakeNotifier()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: FakePrompt(),
            screenLocker: FakeScreenLocker(),
            notifier: notifier,
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler()
        )

        coordinator.handle(.skip)

        #expect(notifier.cancelBreakEndedNotificationCount == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func screenUnlockedFromBreakElapsedAwaitingUnlock_cancelsBreakEndedNotification() {
        let engine = FakeEngine(initialState: .breakElapsedAwaitingUnlock) { event, state, cyclePosition in
            switch (state, event) {
            case (.breakElapsedAwaitingUnlock, .screenUnlocked):
                return (.work(remaining: 5), cyclePosition, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let notifier = FakeNotifier()
        let prompt = FakePrompt()
        let unlockObserver = FakeUnlockObserver()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: prompt,
            screenLocker: FakeScreenLocker(),
            notifier: notifier,
            unlockObserver: unlockObserver,
            tickScheduler: FakeTickScheduler()
        )

        unlockObserver.emitUnlock()

        #expect(notifier.cancelBreakEndedNotificationCount == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func lockedBreakStartPostsLockScreenTimingNotification() {
        let engine = FakeEngine(initialState: .work(remaining: 1)) { event, state, cyclePosition in
            switch (state, event) {
            case (.work(remaining: 1), .tick):
                return (.breakRunning(remaining: 120, locked: true), cyclePosition, [.lockScreen])
            default:
                return (state, cyclePosition, [])
            }
        }
        let notifier = FakeNotifier()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: FakePrompt(),
            screenLocker: FakeScreenLocker(),
            notifier: notifier,
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler()
        )

        coordinator.handle(.tick)

        #expect(notifier.lockedBreakStartedNotificationDurations == [120])
        withExtendedLifetime(coordinator) {}
    }

    @Test func unlockingLockedBreakCancelsLockScreenTimingNotification() {
        let engine = FakeEngine(initialState: .breakRunning(remaining: 120, locked: true)) { event, state, cyclePosition in
            switch (state, event) {
            case (.breakRunning(remaining: 120, locked: true), .screenUnlocked):
                return (.breakRunning(remaining: 120, locked: false), cyclePosition, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let notifier = FakeNotifier()
        let prompt = FakePrompt()
        let unlockObserver = FakeUnlockObserver()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: prompt,
            screenLocker: FakeScreenLocker(),
            notifier: notifier,
            unlockObserver: unlockObserver,
            tickScheduler: FakeTickScheduler()
        )

        unlockObserver.emitUnlock()

        #expect(notifier.cancelLockedBreakStartedNotificationCount == 1)
        #expect(prompt.setPromptCalls.last == .some(.earlyUnlockContinue))
        #expect(notifier.postWorkStartedNotificationCount == 0)
        withExtendedLifetime(coordinator) {}
    }

    @Test func continueEarlySkipsBreakWithoutAutomaticWorkStartedNotification() {
        let engine = FakeEngine(initialState: .breakRunning(remaining: 120, locked: true)) { event, state, cyclePosition in
            switch (state, event) {
            case (.breakRunning(remaining: 120, locked: true), .screenUnlocked):
                return (.breakRunning(remaining: 120, locked: false), cyclePosition, [])
            case (.breakRunning(remaining: 120, locked: false), .skip):
                return (.work(remaining: 300), cyclePosition + 1, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let menu = FakeMenuBar()
        let notifier = FakeNotifier()
        let prompt = FakePrompt()
        let unlockObserver = FakeUnlockObserver()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: menu,
            prompt: prompt,
            screenLocker: FakeScreenLocker(),
            notifier: notifier,
            unlockObserver: unlockObserver,
            tickScheduler: FakeTickScheduler()
        )

        unlockObserver.emitUnlock()
        prompt.onContinueEarly()

        #expect(engine.handledEvents == [.screenUnlocked, .skip])
        #expect(menu.renderedCyclePositions.last == 1)
        #expect(notifier.postWorkStartedNotificationCount == 0)
        withExtendedLifetime(coordinator) {}
    }

    @Test func passiveDismissOfEarlyUnlockPromptLeavesBreakRunning() {
        let engine = FakeEngine(initialState: .breakRunning(remaining: 120, locked: true)) { event, state, cyclePosition in
            switch (state, event) {
            case (.breakRunning(remaining: 120, locked: true), .screenUnlocked):
                return (.breakRunning(remaining: 120, locked: false), cyclePosition, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let prompt = FakePrompt()
        let unlockObserver = FakeUnlockObserver()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: prompt,
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: unlockObserver,
            tickScheduler: FakeTickScheduler()
        )

        unlockObserver.emitUnlock()
        prompt.onPassiveDismiss()

        #expect(engine.handledEvents == [.screenUnlocked])
        #expect(engine.state == .breakRunning(remaining: 120, locked: false))
        withExtendedLifetime(coordinator) {}
    }

    @Test func unlockedBreakExpiryPostsAutomaticWorkStartedNotification() {
        let engine = FakeEngine(initialState: .breakRunning(remaining: 1, locked: false)) { event, state, cyclePosition in
            switch (state, event) {
            case (.breakRunning(remaining: 1, locked: false), .tick):
                return (.work(remaining: 300), cyclePosition + 1, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let notifier = FakeNotifier()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: FakePrompt(),
            screenLocker: FakeScreenLocker(),
            notifier: notifier,
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler()
        )

        coordinator.handle(.tick)

        #expect(notifier.postWorkStartedNotificationCount == 1)
        withExtendedLifetime(coordinator) {}
    }

    @Test func resetWhileAwaitingPostMeetingDecisionDismissesPopover() {
        let engine = FakeEngine(initialState: .awaitingPostMeetingDecision) { event, state, cyclePosition in
            switch (state, event) {
            case (.awaitingPostMeetingDecision, .reset):
                return (.idle, 0, [])
            default:
                return (state, cyclePosition, [])
            }
        }
        let prompt = FakePrompt()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: prompt,
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler()
        )

        coordinator.handle(.reset)

        #expect(prompt.setPromptCalls.last == .some(nil))
        withExtendedLifetime(coordinator) {}
    }

    @Test func skipFromWorkInvokesMeetingQuery() {
        let engine = FakeEngine(initialState: .work(remaining: 10)) { event, state, cyclePosition in
            switch (state, event) {
            case (.work, .skip):
                return (.work(remaining: 0), cyclePosition, [])
            case (.work(remaining: 0), .meetingActive(false)):
                return (.breakRunning(remaining: 2, locked: true), cyclePosition, [.lockScreen])
            default:
                return (state, cyclePosition, [])
            }
        }
        let meetingDetector = FakeMeetingDetector(isMeetingActiveValue: false)
        let queryLog = EventLog()
        meetingDetector.onQuery = { queryLog.append("query") }
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: FakeMenuBar(),
            prompt: FakePrompt(),
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler(),
            meetingDetector: meetingDetector
        )

        queryLog.reset()
        coordinator.handle(.skip)

        #expect(queryLog.values == ["query"])
        #expect(engine.handledEvents == [.skip, .meetingActive(false)])
        withExtendedLifetime(coordinator) {}
    }

    @Test func menuBarCallbacksDispatchEvents() {
        let engine = FakeEngine(initialState: .work(remaining: 5))
        let menu = FakeMenuBar()
        let coordinator = AppCoordinator(
            engine: engine,
            menuBar: menu,
            prompt: FakePrompt(),
            screenLocker: FakeScreenLocker(),
            notifier: FakeNotifier(),
            unlockObserver: FakeUnlockObserver(),
            tickScheduler: FakeTickScheduler()
        )

        menu.onPause()
        menu.onResume()
        menu.onSkip()
        menu.onReset()

        #expect(engine.handledEvents == [.pause, .resume, .skip, .reset])
        withExtendedLifetime(coordinator) {}
    }

    @Test func unlockObserverFiresForSessionActiveNotification() {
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

    @Test func unlockObserverFiresForDistributedScreenUnlockNotification() {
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
    var cyclePosition: Int
    var handledEvents: [PomodoroEvent] = []
    var updatedDurations: [DurationUpdate] = []
    private let transition: (PomodoroEvent, PomodoroState, Int) -> (PomodoroState, Int, [PomodoroEffect])

    init(
        initialState: PomodoroState,
        cyclePosition: Int = 0,
        transition: @escaping (PomodoroEvent, PomodoroState, Int) -> (PomodoroState, Int, [PomodoroEffect]) = { _, state, cyclePosition in
            (state, cyclePosition, [])
        }
    ) {
        state = initialState
        self.cyclePosition = cyclePosition
        self.transition = transition
    }

    func handle(_ event: PomodoroEvent) -> [PomodoroEffect] {
        handledEvents.append(event)
        let (nextState, nextCyclePosition, effects) = transition(event, state, cyclePosition)
        state = nextState
        cyclePosition = nextCyclePosition
        return effects
    }

    func updateDurations(workDuration: Int, shortBreakDuration: Int, longBreakDuration: Int) {
        updatedDurations.append(
            DurationUpdate(
                work: workDuration,
                shortBreak: shortBreakDuration,
                longBreak: longBreakDuration
            )
        )
    }
}

private struct DurationUpdate: Equatable {
    let work: Int
    let shortBreak: Int
    let longBreak: Int
}

private final class FakePrompt: StatusItemPrompting {
    var onTakeBreak: () -> Void = {}
    var onSkipToNextWork: () -> Void = {}
    var onContinueEarly: () -> Void = {}
    var onPassiveDismiss: () -> Void = {}
    private(set) var setPromptCalls: [StatusItemPrompt?] = []
    private(set) var maxConcurrentShown = 0
    private var isShown = false
    var simulatePassiveDismissOnButtonAction = false

    func setPrompt(_ prompt: StatusItemPrompt?) {
        setPromptCalls.append(prompt)
        let wasShown = isShown
        isShown = prompt != nil
        if isShown { maxConcurrentShown = 1 }
        if simulatePassiveDismissOnButtonAction, wasShown, prompt == nil {
            onPassiveDismiss()
        }
    }
}

private final class ImmediatelyDismissingPrompt: StatusItemPrompting {
    var onTakeBreak: () -> Void = {}
    var onSkipToNextWork: () -> Void = {}
    var onContinueEarly: () -> Void = {}
    var onPassiveDismiss: () -> Void = {}

    func setPrompt(_ prompt: StatusItemPrompt?) {
        if prompt != nil {
            onPassiveDismiss()
        }
    }
}

private final class FakeMenuBar: MenuRendering {
    var onStart: () -> Void = {}
    var onPause: () -> Void = {}
    var onResume: () -> Void = {}
    var onSkip: () -> Void = {}
    var onReset: () -> Void = {}
    var onOpenPreferences: () -> Void = {}
    var renderedStates: [PomodoroState] = []
    var renderedCyclePositions: [Int] = []
    var onRender: ((PomodoroState) -> Void)?

    func render(state: PomodoroState, cyclePosition: Int) {
        renderedStates.append(state)
        renderedCyclePositions.append(cyclePosition)
        onRender?(state)
    }
}

private final class FakePreferencesStore: PreferencesStoring {
    var workDuration: Int {
        didSet { onChange?() }
    }

    var shortBreakDuration: Int {
        didSet { onChange?() }
    }

    var longBreakDuration: Int {
        didSet { onChange?() }
    }

    var soundEnabled: Bool {
        didSet { onChange?() }
    }

    var onChange: (() -> Void)?

    init(
        workDuration: Int = 25 * 60,
        shortBreakDuration: Int = 5 * 60,
        longBreakDuration: Int = 15 * 60,
        soundEnabled: Bool = true
    ) {
        self.workDuration = workDuration
        self.shortBreakDuration = shortBreakDuration
        self.longBreakDuration = longBreakDuration
        self.soundEnabled = soundEnabled
    }
}

private final class FakeScreenLocker: ScreenLocking {
    private(set) var lockCount = 0
    var onLock: (() -> Void)?

    func lockScreen() {
        lockCount += 1
        onLock?()
    }
}

private final class FakeNotifier: Notifying {
    private(set) var requestAuthorizationCount = 0
    private(set) var lockedBreakStartedNotificationDurations: [Int] = []
    private(set) var cancelLockedBreakStartedNotificationCount = 0
    private(set) var playBreakEndedSoundCount = 0
    private(set) var postBreakEndedNotificationCount = 0
    private(set) var postWorkStartedNotificationCount = 0
    private(set) var cancelBreakEndedNotificationCount = 0

    func requestAuthorization() {
        requestAuthorizationCount += 1
    }

    func postLockedBreakStartedNotification(durationSeconds: Int) {
        lockedBreakStartedNotificationDurations.append(durationSeconds)
    }

    func cancelLockedBreakStartedNotification() {
        cancelLockedBreakStartedNotificationCount += 1
    }

    func playBreakEndedSound() {
        playBreakEndedSoundCount += 1
    }

    func postBreakEndedNotification() {
        postBreakEndedNotificationCount += 1
    }

    func postWorkStartedNotification() {
        postWorkStartedNotificationCount += 1
    }

    func cancelBreakEndedNotification() {
        cancelBreakEndedNotificationCount += 1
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

private final class FakeMeetingDetector: MeetingDetecting {
    var isMeetingActiveValue: Bool
    private(set) var startPollingCount = 0
    private(set) var stopPollingCount = 0
    private(set) var lastPollingInterval: TimeInterval?
    var onQuery: (() -> Void)?
    private var onChange: ((Bool) -> Void)?

    init(isMeetingActiveValue: Bool) {
        self.isMeetingActiveValue = isMeetingActiveValue
    }

    var isMeetingActive: Bool {
        onQuery?()
        return isMeetingActiveValue
    }

    func startPolling(every interval: TimeInterval, onChange: @escaping (Bool) -> Void) {
        startPollingCount += 1
        lastPollingInterval = interval
        self.onChange = onChange
    }

    func stopPolling() {
        stopPollingCount += 1
        onChange = nil
    }

    func emitChange(_ isActive: Bool) {
        onChange?(isActive)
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

    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {}

    func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {}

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

private final class EventLog {
    private(set) var values: [String] = []

    func append(_ value: String) {
        values.append(value)
    }

    func reset() {
        values.removeAll()
    }
}
