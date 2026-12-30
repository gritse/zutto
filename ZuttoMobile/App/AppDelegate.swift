//
//  AppDelegate.swift
//  Zutto
//

import UIKit
import UserNotifications
import ZuttoEngine

/// What the system tells an app's delegate alone: Apple's token for the app, and that a
/// notification arrives while the app is in front. It hands both to the app's own store and
/// decides nothing, whatever the screens are over; a made-up store is told nothing.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    /// The system wants to know its delegate before the app has started. The store is not asked
    /// for here: it is made with the first screen.
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self

        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        store?.took(notificationToken: token)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        store?.took(notificationToken: nil)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        switch store?.arrived(notification: notification.request.content.userInfo) {
        case .banner: [.banner, .list]
        case .bannerWithSound: [.banner, .list, .sound]
        case nil: []
        }
    }

    private var store: ZuttoStore? {
        let store = ZuttoStore.ofThisApp

        return store.isMadeUp ? nil : store
    }
}
