//
//  AppDelegate.swift
//  Zutto
//

import UIKit
import UserNotifications
import ZuttoEngine

/// What the system tells an app's delegate alone: Apple's token for the app, and that a
/// notification arrives while the app is in front, or was tapped. It hands all of it to the app's
/// own store and decides nothing, whatever the screens are over; a made-up store is told nothing.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    /// The system wants to know its delegate before the app has started. The store is not asked
    /// for here: it is made with the first screen.
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self

        return true
    }

    /// The app starts for a notification that was tapped. This comes before the first screen,
    /// which so begins with the right tab; the delegate is told of the same tap once more.
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let response = options.notificationResponse {
            tapped(response.notification)
        }

        return UISceneConfiguration(name: nil, sessionRole: session.role)
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        shown?.took(notificationToken: token)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        shown?.took(notificationToken: nil)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        options(for: notification.request.content.userInfo)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        tapped(response.notification)
    }

    /// What is shown of a notification while the app is in front, by what it came with.
    func options(for payload: [AnyHashable: Any]) -> UNNotificationPresentationOptions {
        switch shown?.arrived(notification: payload) {
        case .banner: [.banner, .list]
        case .bannerWithSound: [.banner, .list, .sound]
        case .nothing, nil: []
        }
    }

    private func tapped(_ notification: UNNotification) {
        shown?.tapped(notification: notification.request.content.userInfo, from: notification.date)
    }

    /// Whom all of it is handed to: the app's own stores, unless they are made up. A test has
    /// its own.
    lazy var shown: ShownStore? = ZuttoStore.ofThisApp.isMadeUp ? nil : .ofThisApp
}
