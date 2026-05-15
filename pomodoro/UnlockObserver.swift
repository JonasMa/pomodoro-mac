import AppKit
import Foundation

final class UnlockObserver: NSObject, UnlockObserving {
    private static let distributedUnlockNotification = Notification.Name("com.apple.screenIsUnlocked")

    var onUnlock: (() -> Void)?

    private let workspaceNotificationCenter: NotificationCenter
    private let distributedNotificationCenter: NotificationCenter

    init(
        workspaceNotificationCenter: NotificationCenter = NSWorkspace.shared.notificationCenter,
        distributedNotificationCenter: NotificationCenter = DistributedNotificationCenter.default()
    ) {
        self.workspaceNotificationCenter = workspaceNotificationCenter
        self.distributedNotificationCenter = distributedNotificationCenter
        super.init()

        workspaceNotificationCenter.addObserver(
            self,
            selector: #selector(handleUnlockNotification(_:)),
            name: NSWorkspace.sessionDidBecomeActiveNotification,
            object: nil
        )

        distributedNotificationCenter.addObserver(
            self,
            selector: #selector(handleUnlockNotification(_:)),
            name: Self.distributedUnlockNotification,
            object: nil
        )
    }

    deinit {
        workspaceNotificationCenter.removeObserver(self)
        distributedNotificationCenter.removeObserver(self)
    }

    @objc private func handleUnlockNotification(_ notification: Notification) {
        onUnlock?()
    }
}
