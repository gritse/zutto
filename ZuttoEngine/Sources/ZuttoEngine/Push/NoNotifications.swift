//
//  NoNotifications.swift
//  ZuttoEngine
//

internal import Foundation

/// No notifications at all: nobody is asked for anything, and Apple gives no token. The app
/// has it as long as there is no screen that turns notifications on, and a made-up store for
/// good.
final class NoNotifications: NotificationAsking, PushTokenAsking {
    var onToken: (Data?) -> Void = { _ in }

    func permission() async -> PushPermission {
        .notAsked
    }

    func ask() async -> PushPermission {
        .notAsked
    }

    func takeAllAway() {}

    func askForToken() {
        onToken(nil)
    }

    func giveUpToken() {}
}
