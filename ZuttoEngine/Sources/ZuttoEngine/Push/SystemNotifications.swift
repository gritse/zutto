//
//  SystemNotifications.swift
//  ZuttoEngine
//

internal import Foundation
internal import os
internal import UserNotifications
internal import ZuttoPush

/// The system's notifications of this app: the only file of the engine that names them.
final class SystemNotifications: NotificationAsking {
    /// Asked for with the first thing that needs it, and not as the store is made: the system
    /// halts a process that is no app, as one that runs a package's tests is, for asking.
    ///
    /// The system is then told what it shows of a tab's notification while the person hides
    /// previews; otherwise it says "Notification". That asks nobody for anything.
    private lazy var center: UNUserNotificationCenter = {
        let center = UNUserNotificationCenter.current()

        center.setNotificationCategories([
            UNNotificationCategory(
                identifier: PushNotice.category,
                actions: [],
                intentIdentifiers: [],
                hiddenPreviewsBodyPlaceholder: String(localized: .engine("A tab has news"))
            ),
        ])

        return center
    }()

    func permission() async -> PushPermission {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied

        // Whatever else there is, or will be, lets something through.
        default: .allowed
        }
    }

    func ask() async -> PushPermission {
        do {
            _ = try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            let error = error as NSError

            EngineLog.push.error("The person could not be asked for notifications: \(error.domain, privacy: .public) \(error.code, privacy: .public)")
        }

        return await permission()
    }

    func takeAllAway() {
        center.removeAllDeliveredNotifications()
    }

    func takeAway(_ name: String) {
        center.removeDeliveredNotifications(withIdentifiers: [name])
    }

    func show(number: Int) {
        center.setBadgeCount(number)
    }
}
