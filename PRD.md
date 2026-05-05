# PRD: Mac Pomodoro App with Meeting-Aware Screen Lock

## Problem Statement

I work at my Mac and want the discipline of a Pomodoro cycle, but plain timers are easy to ignore. I need the end of each work block to *physically interrupt* me by locking the screen, so the break is non-negotiable. The catch: if I'm in a video meeting when the timer ends, locking the screen would be disruptive and embarrassing. Existing Pomodoro apps either don't lock the screen, or lock it without any awareness of meetings.

## Solution

A native macOS menu-bar Pomodoro app that runs the classic 25/5/15-every-4 cycle and locks the screen at the end of every work block — *unless* the webcam is currently in use, in which case the lock is suppressed and the user is prompted to start a break (or skip to the next work session) once the meeting ends. Locking is enforced via a real password-required system lock; breaks are time-buffered so unlocking the screen early doesn't let me start working again before the break has elapsed.

## User Stories

1. As a focus-seeking user, I want a menu-bar app that shows the active timer's remaining time (e.g. `🍅 23:45`), so that I always know how long is left in the current block without opening anything.
2. As a focus-seeking user, I want the app to launch in an idle state so that I start work on my own terms.
3. As a focus-seeking user, I want a menu-bar dropdown with Start Work / Pause / Resume / Skip / Reset so that I have full manual control over the cycle.
4. As a focus-seeking user, I want the screen to lock automatically when a 25-minute work block ends, so that I'm forced to take the break.
5. As a focus-seeking user, I want the lock to require my password (real lock, not display sleep), so that I can't trivially bypass the break.
6. As a focus-seeking user, I want the break to start running while the screen is locked, so that the break time begins immediately at lock.
7. As a focus-seeking user, I want to be able to unlock the screen during a break, so that I'm not trapped if I need my Mac for something non-work.
8. As a focus-seeking user, I want unlocking during a break to *not* immediately start the next work session — the next work session should only begin once the break time has fully elapsed AND I'm unlocked, so that the break still functions as a real break.
9. As a focus-seeking user, I want a system sound (Hero/Glass) and a lock-screen notification when the break ends, so that I know it's time to come back.
10. As a focus-seeking user, I want the screen to *stay locked* after the break ends until I unlock manually, so that resuming work is a deliberate act.
11. As a focus-seeking user, I want the next work session to start automatically the moment I unlock after a completed break, so there's no extra friction.
12. As a focus-seeking user with frequent meetings, I want the app to detect when my webcam is in use, so that it can treat that as "I'm in a meeting."
13. As a meeting attendee, I want the screen lock to be skipped if a meeting is active when the work timer ends, so that I'm not forcibly locked out mid-call.
14. As a meeting attendee, I want the app to silently wait for my meeting to end (no visible notifications during the meeting), so that I'm not distracted.
15. As a meeting attendee, I want the app to detect when my webcam turns off and surface a menu-bar popover offering "Take break now" or "Skip to next work" so that I can choose what makes sense post-meeting.
16. As a meeting attendee, I want a "Take break" choice that starts the break timer without locking the screen (since I'm already at my desk and just finished a meeting), so that the break still happens but doesn't feel jarring.
17. As a meeting attendee, I want a "Skip to next work" choice that immediately starts a new 25-minute work block, so that I can keep momentum if I just want to keep going.
18. As a user joining a meeting mid-pomodoro, I want the work timer to keep running (meetings count as work for timing purposes), so that the cycle isn't disrupted.
19. As a user in a long meeting that runs past my work block, I want the app to silently wait for the meeting to end and then prompt me, so that I don't have to manage state mid-call.
20. As a privacy-conscious user, I want the app to detect webcam usage *without claiming the camera itself*, so that no camera permission prompt appears and macOS isn't told this app uses my camera.
21. As a Pomodoro user, I want the classic structure (25 work / 5 short break / 15 long break, long break every 4 cycles) by default, so that I get the standard experience.
22. As a Pomodoro user, I want to see my cycle position (e.g. "2/4 to long break") in the dropdown menu, so that I can pace my day.
23. As a Pomodoro user, I want to configure the durations of work, short break, and long break in preferences, so that I can adjust as my preferences change.
24. As a Pomodoro user, I want to be able to turn the end-of-break sound on or off in preferences, so that I can use the app in quiet environments.
25. As a user restarting my Mac, I want the app to start fresh in idle state on launch, so that there's no stale timer state to worry about.
26. As a user who occasionally crashes the app, I want app launch to be a clean idle state with no recovery flow, so that the failure mode is simple.

## Implementation Decisions

### Stack & distribution
- Native Swift + SwiftUI menu-bar application (`LSUIElement = true` in Info.plist; no Dock icon).
- Personal use, unsigned. Free to use private APIs and link against private frameworks.
- No App Store distribution; no notarization required.

### Modules

The app is built around five deep modules and a thin coordinator + view layer:

1. **`PomodoroEngine`** — the core state machine. Pure logic, no platform dependencies.
   - **Inputs (events):** `start`, `pause`, `resume`, `skip`, `reset`, `tick`, `meetingActive(Bool)`, `screenUnlocked`, `userChosePromptOption(takeBreak | skipToWork)`.
   - **Outputs:** the new state, plus a list of effects to perform: `lockScreen`, `playBreakEndedSound`, `postLockScreenNotification`, `showPostMeetingPrompt`, `dismissPostMeetingPrompt`.
   - **States:** `idle`, `work(remaining)`, `awaitingMeetingEnd`, `breakRunning(remaining, locked: Bool)`, `breakElapsedAwaitingUnlock`, `paused(prevState)`. Cycle counter (1..4) lives on the engine.
   - The full behavioral spec lives here. The platform layer is a dumb effect interpreter.

2. **`MeetingDetector`** — wraps `CMIOObjectGetPropertyData` on `kCMIOObjectSystemObject` querying `kCMIOHardwarePropertyDevices` and `kCMIODevicePropertyDeviceIsRunningSomewhere` per device. Public interface exposes a current `isMeetingActive` boolean and a method to start/stop polling at a configurable interval. Engaged only while engine is in `awaitingMeetingEnd` state (~2s polling); also queried once at the moment a work timer hits zero.

3. **`ScreenLocker`** — single function `lockScreen()`. Implementation `dlopen`s `/System/Library/PrivateFrameworks/login.framework/login`, `dlsym`s `SACLockScreenImmediate`, and calls it. Tiny, encapsulated, easy to mock.

4. **`Notifier`** — wraps `UNUserNotificationCenter` for the lock-screen "break over" notification, and `NSSound` for the system sound (Hero/Glass). Requests notification permission on first run.

5. **`UnlockObserver`** — observes `NSWorkspace.shared.notificationCenter` for `screensDidUnlockNotification` (and locked counterpart for symmetry). Forwards to the engine as `screenUnlocked` events.

**View / coordination layer:**

6. **`MenuBarController`** — owns `NSStatusItem`, renders the countdown text + tomato icon, builds the dropdown menu (state, controls, cycle position), and shows the post-meeting prompt as an `NSPopover` anchored to the status item. Translates user clicks into engine events.

7. **`PreferencesStore`** — `UserDefaults` wrapper. Stores work/short-break/long-break durations and `soundEnabled`. Provides defaults (25/5/15, sound on) when keys are missing.

8. **`AppCoordinator`** — top-level wiring. Owns the engine; subscribes to meeting/unlock event sources; dispatches engine effects to `ScreenLocker`, `Notifier`, `MenuBarController`. Drives a 1Hz timer that injects `tick` events while a timer is running.

### Behavioral contract (key transitions)

- `work(0)` + meeting OFF → effect `lockScreen`, transition to `breakRunning(duration, locked: true)`.
- `work(0)` + meeting ON → transition to `awaitingMeetingEnd`, no effect (silent).
- In `awaitingMeetingEnd`, when `meetingActive(false)` arrives → effect `showPostMeetingPrompt`.
- Prompt response `takeBreak` → transition to `breakRunning(duration, locked: false)` (no lock effect).
- Prompt response `skipToWork` → transition to `work(workDuration)`, increment cycle counter as if break ran.
- `breakRunning(0, locked: true)` → effect `playBreakEndedSound`, effect `postLockScreenNotification`, transition to `breakElapsedAwaitingUnlock`.
- `breakRunning(remaining > 0, locked: true)` + `screenUnlocked` → transition to `breakRunning(remaining, locked: false)`. No work-start yet.
- `breakRunning(0, locked: false)` → transition to `work(workDuration)`. (User unlocked early; break elapsed in the background; next work begins.)
- `breakElapsedAwaitingUnlock` + `screenUnlocked` → transition to `work(workDuration)`.
- Cycle counter: increments on every completed break. Every 4th break uses `longBreakDuration`.

### Permissions
- **Camera permission:** NOT requested. `kCMIODevicePropertyDeviceIsRunningSomewhere` does not require entitlement and does not claim the camera.
- **Notifications permission:** requested on first run via `UNUserNotificationCenter`.
- No accessibility permission required.

### Out of scope for v1
See the dedicated section below.

## Testing Decisions

### What makes a good test here
- **Test external behavior, not implementation.** For the engine: assert state transitions and emitted effects given an event sequence — never reach into private fields.
- **Drive time deterministically.** The engine should accept `tick` as an explicit event (it does), so tests advance time by injecting ticks rather than waiting on real timers.
- **Stub the platform.** For the meeting detector, abstract the camera-state source behind an internal protocol so tests can publish `isMeetingActive` events without invoking CMIO.

### Modules with tests
1. **`PomodoroEngine`** — covered exhaustively. Test cases include: classic full cycle (work→lock+break→unlock-after→work), unlock during break (next work waits for break to elapse), meeting active at end-of-work (no lock, awaits meeting end), meeting ends → prompt → take break (no lock, break runs), meeting ends → prompt → skip to work, long-break-every-4 cadence, pause/resume preserves remaining time, skip from each state, reset from each state.
2. **`MeetingDetector`** — covered behaviorally with a fake camera-state source. Test cases: emits `true` when fake source reports any device running, `false` when none, transitions emit observer callbacks, polling interval is honored (using a synthetic clock), stopping the detector halts callbacks. CMIO itself is not exercised in tests.

Modules NOT tested in v1: `ScreenLocker`, `Notifier`, `UnlockObserver`, `MenuBarController`, `PreferencesStore`, `AppCoordinator`. These are thin wrappers over platform APIs or view glue; test value is low and integration testing on a real Mac during development is sufficient.

### Prior art
None — greenfield repo. Use Swift's native `XCTest` with the standard SwiftPM test target layout.

## Out of Scope

- **Microphone-based meeting detection.** Webcam-only for v1; mic detection (for camera-off meetings) explicitly deferred.
- **Application-name detection** (Zoom / Meet / Teams running in foreground). Webcam is the only signal.
- **Mid-work meeting handling.** Joining a meeting partway through a work block does not pause/reset/affect the timer.
- **Stats and history.** No tracking of completed pomodoros, no daily counts, no charts.
- **Long-break visual distinction in the menu bar.** Cycle position appears only in the opened dropdown.
- **Global hotkeys** for Start/Pause/Skip.
- **Launch at login.**
- **Persistence across app restart, system restart, or sleep.** Timer state is not saved; app launches idle.
- **Full preferences window.** v1 prefs cover only durations and sound on/off; UI can be a simple SwiftUI form sheet.
- **Distribution polish:** code signing, notarization, DMG, auto-update. Personal use only.
- **Accessibility audit / VoiceOver labels.** Not in v1; revisit if the app expands beyond personal use.
- **Multi-display, screen-recording, and external-display considerations.** Lock affects the whole login session as the system normally does; no special handling.
- **Do Not Disturb / Focus mode integration.** Notifications behave as macOS allows; no special suppression logic.
- **External webcam disconnection edge cases.** The CMIO query naturally reports correct state.

## Further Notes

- **Private-API risk.** `SACLockScreenImmediate` is private and unsupported. If Apple removes or renames it in a future macOS, the lock action will fail; the rest of the app continues to work. Acceptable for personal use.
- **CMIO without claiming the camera.** `kCMIODevicePropertyDeviceIsRunningSomewhere` reflects the system-wide green-dot state. Querying it does not turn on the camera, does not require `NSCameraUsageDescription`, and does not surface a TCC prompt.
- **Timer drift.** A 1Hz wall-clock tick driven from the coordinator is sufficient for human-perceptible accuracy. The engine subtracts elapsed seconds rather than counting ticks, so missed ticks (during sleep, etc.) self-correct on the next tick.
- **Sleep / lid-close behavior.** If the Mac sleeps mid-work, on wake the elapsed wall time will likely have exceeded the remaining work time. The engine handles this by clamping `remaining` at 0 and immediately transitioning to the lock effect (or `awaitingMeetingEnd` if webcam is on at the moment of evaluation).
- **Future extensions deliberately enabled by the architecture:** swapping the `MeetingDetector` for a richer source (mic, app-name) is a single-module change; persistence, stats, and a global hotkey can be added without touching the engine.
