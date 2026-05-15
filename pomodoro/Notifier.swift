import AppKit
import Foundation
import UserNotifications

protocol UserNotificationCentering: AnyObject {
    func authorizationStatus(_ completion: @escaping (UNAuthorizationStatus) -> Void)
    func notificationSettings(_ completion: @escaping (NotificationSettingsSnapshot) -> Void)
    func requestAuthorization(options: UNAuthorizationOptions, completion: @escaping (Bool, Error?) -> Void)
    func add(_ request: UNNotificationRequest, withCompletionHandler completionHandler: ((Error?) -> Void)?)
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
    func removeDeliveredNotifications(withIdentifiers identifiers: [String])
    var delegate: UNUserNotificationCenterDelegate? { get set }
}

struct NotificationSettingsSnapshot {
    let authorizationStatus: UNAuthorizationStatus
    let alertSetting: UNNotificationSetting
    let lockScreenSetting: UNNotificationSetting
    let notificationCenterSetting: UNNotificationSetting
}

protocol NotificationPromptControlling {
    func prepareForPrompt()
    func finishPrompt()
}

final class Notifier: NSObject, Notifying {
    private let notificationCenter: any UserNotificationCentering
    private let promptController: any NotificationPromptControlling
    private let dispatchToMain: (@escaping () -> Void) -> Void

    init(
        notificationCenter: any UserNotificationCentering = UserNotificationCenterAdapter(),
        promptController: any NotificationPromptControlling = AppNotificationPromptController(),
        dispatchToMain: @escaping (@escaping () -> Void) -> Void = { work in
            DispatchQueue.main.async(execute: work)
        }
    ) {
        self.notificationCenter = notificationCenter
        self.promptController = promptController
        self.dispatchToMain = dispatchToMain
        super.init()
        self.notificationCenter.delegate = self
    }

    func requestAuthorization() {
        notificationCenter.notificationSettings { [dispatchToMain, notificationCenter, promptController] settings in
            let needsPrompt = settings.authorizationStatus == .notDetermined

            dispatchToMain {
                if needsPrompt {
                    promptController.prepareForPrompt()
                }

                notificationCenter.requestAuthorization(options: [.alert, .sound]) { _, _ in
                    dispatchToMain {
                        promptController.finishPrompt()
                    }
                }
            }
        }
    }

    func playBreakEndedSound() {
        let soundNames = [NSSound.Name("Hero"), NSSound.Name("Glass")]

        for soundName in soundNames {
            if let sound = NSSound(named: soundName) {
                sound.play()
                return
            }
        }
    }

    func postLockedBreakStartedNotification(durationSeconds: Int) {
        let content = UNMutableNotificationContent()
        content.title = "Break started"
        content.body = Self.lockedBreakBody(durationSeconds: durationSeconds)
        content.sound = nil
        content.interruptionLevel = .timeSensitive

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)

        let request = UNNotificationRequest(
            identifier: "break-started",
            content: content,
            trigger: trigger
        )

        notificationCenter.add(request) { error in
            if let error {
                Self.log("failed to post locked-break notification: \(error.localizedDescription)")
            } else {
                Self.log("posted locked-break notification")
            }
        }
    }

    func cancelLockedBreakStartedNotification() {
        notificationCenter.removePendingNotificationRequests(withIdentifiers: ["break-started"])
        notificationCenter.removeDeliveredNotifications(withIdentifiers: ["break-started"])
    }

    func cancelBreakEndedNotification() {
        notificationCenter.removePendingNotificationRequests(withIdentifiers: ["break-ended"])
        notificationCenter.removeDeliveredNotifications(withIdentifiers: ["break-ended"])
    }

    func postBreakEndedNotification() {
        notificationCenter.notificationSettings { [notificationCenter] settings in
            if settings.authorizationStatus != .authorized || settings.alertSetting != .enabled {
                Self.log("notifications are not fully enabled for alerts")
            }
            if settings.lockScreenSetting != .enabled {
                Self.log("lock screen notifications are disabled in macOS settings for this app or system-wide")
            }

            let content = UNMutableNotificationContent()
            content.title = "Break finished"
            content.body = "Break over, unlock to start work."
            content.sound = nil
            content.interruptionLevel = .timeSensitive

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
            let request = UNNotificationRequest(
                identifier: "break-ended",
                content: content,
                trigger: trigger
            )

            notificationCenter.add(request) { error in
                if let error {
                    Self.log("failed to schedule break-ended notification: \(error.localizedDescription)")
                } else {
                    Self.log("scheduled break-ended notification")
                }
            }
        }
    }

    func postWorkStartedNotification() {
        let content = UNMutableNotificationContent()
        content.title = "Break finished"
        content.body = "Break finished. Work resumed automatically."
        content.sound = nil
        content.interruptionLevel = .active

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(
            identifier: "work-started",
            content: content,
            trigger: trigger
        )

        notificationCenter.add(request) { error in
            if let error {
                Self.log("failed to schedule work-started notification: \(error.localizedDescription)")
            } else {
                Self.log("scheduled work-started notification")
            }
        }
    }

    private static func log(_ message: String) {
        FileHandle.standardError.write(Data("Notifier: \(message)\n".utf8))
    }

    private nonisolated static func lockedBreakBody(durationSeconds: Int) -> String {
        let minutes = max(1, durationSeconds / 60)
        let unit = minutes == 1 ? "minute" : "minutes"
        return "Break for \(minutes) \(unit)."
    }
}

extension Notifier: UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }
}

final class UserNotificationCenterAdapter: UserNotificationCentering {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func authorizationStatus(_ completion: @escaping (UNAuthorizationStatus) -> Void) {
        center.getNotificationSettings { settings in
            completion(settings.authorizationStatus)
        }
    }

    func requestAuthorization(options: UNAuthorizationOptions, completion: @escaping (Bool, Error?) -> Void) {
        center.requestAuthorization(options: options, completionHandler: completion)
    }

    func notificationSettings(_ completion: @escaping (NotificationSettingsSnapshot) -> Void) {
        center.getNotificationSettings { settings in
            completion(
                NotificationSettingsSnapshot(
                    authorizationStatus: settings.authorizationStatus,
                    alertSetting: settings.alertSetting,
                    lockScreenSetting: settings.lockScreenSetting,
                    notificationCenterSetting: settings.notificationCenterSetting
                )
            )
        }
    }

    func add(_ request: UNNotificationRequest, withCompletionHandler completionHandler: ((Error?) -> Void)?) {
        center.add(request, withCompletionHandler: completionHandler)
    }

    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    var delegate: UNUserNotificationCenterDelegate? {
        get { center.delegate }
        set { center.delegate = newValue }
    }
}

struct AppNotificationPromptController: NotificationPromptControlling {
    func prepareForPrompt() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func finishPrompt() {
        NSApp.setActivationPolicy(.accessory)
    }
}
