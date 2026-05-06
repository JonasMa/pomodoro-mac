import AppKit
import Foundation

final class UnlockObserver: NSObject, UnlockObserving {
    var onUnlock: (() -> Void)?

    private let workspaceNotificationCenter: NotificationCenter

    init(workspaceNotificationCenter: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.workspaceNotificationCenter = workspaceNotificationCenter
        super.init()

        workspaceNotificationCenter.addObserver(
            self,
            selector: #selector(handleUnlockNotification(_:)),
            name: NSWorkspace.sessionDidBecomeActiveNotification,
            object: nil
        )
    }

    deinit {
        workspaceNotificationCenter.removeObserver(self)
    }

    @objc private func handleUnlockNotification(_ notification: Notification) {
        onUnlock?()
    }
}
