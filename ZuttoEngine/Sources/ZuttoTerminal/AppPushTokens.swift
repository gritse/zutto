//
//  AppPushTokens.swift
//  ZuttoTerminal
//

#if os(iOS)

internal import UIKit
internal import ZuttoEngine

/// Apple's token for this app, as UIKit asks for it. The answer comes to the app's delegate,
/// which hands it to the store.
final class AppPushTokens: PushTokenAsking {
    func askForToken() {
        UIApplication.shared.registerForRemoteNotifications()
    }

    func giveUpToken() {
        UIApplication.shared.unregisterForRemoteNotifications()
    }
}

#endif
