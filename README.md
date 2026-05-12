# Pomodoro

Menu bar Pomodoro app for macOS with meeting-aware screen locking.

## Lock-Screen Notifications

To see the full break notification content on the lock screen, macOS notification settings must allow previews there.

In `System Settings -> Notifications`, make sure:

- `Show previews` is set to `Always`
- `Show notifications when screen is locked` is set to `Allow Notifications`
- The `Pomodoro` app has `Allow notifications` enabled

If previews are set to `When Unlocked`, the lock screen may only show a generic label like `Pomodoro: Notification` until you unlock.

## Development

Run unit tests with:

```sh
xcodebuild test -scheme pomodoro -destination 'platform=macOS' -only-testing:pomodoroTests
```
