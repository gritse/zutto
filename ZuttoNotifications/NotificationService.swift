//
//  NotificationService.swift
//  ZuttoNotifications
//

import Foundation
import UserNotifications
import ZuttoPush

/// What the system runs when a message of a machine arrives, before it shows it, also while
/// the app is not running: it opens the message and has the notification say what is in it.
///
/// What is shown is decided in `ZuttoPush` (`PushShowing`), where tests reach it. Here it is
/// only carried out, at once and in a row: nothing is waited for, so the time the system
/// gives cannot run out, and nothing has to be said about that. Whatever is wrong, the text
/// the message came with stays, which is also what the system shows if this ends early.
final class NotificationService: UNNotificationServiceExtension {
    override func didReceive(_ request: UNNotificationRequest, withContentHandler handOver: @escaping (UNNotificationContent) -> Void) {
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent else {
            handOver(request.content)

            return
        }

        let had = (seen: SeenFile.read(), waiting: SharedWaiting.read())
        var (seen, waiting) = had

        content.show(.of(content.userInfo, with: SharedKeys.read(), seen: &seen, waiting: &waiting, now: Int(Date.now.timeIntervalSince1970 * 1_000)))

        // Before the notification is handed over, as the system may end this process then.
        if seen != had.seen {
            SeenFile.write(seen)
        }

        if waiting != had.waiting {
            SharedWaiting.write(waiting)
        }

        handOver(content)
    }
}
