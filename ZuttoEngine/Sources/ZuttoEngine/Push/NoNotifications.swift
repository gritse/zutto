//
//  NoNotifications.swift
//  ZuttoEngine
//

/// No notifications at all: nobody is asked for anything, Apple gives no token, and the icon
/// has no number. For the app's demo and for tests that connect for real, whose phone is the
/// person's own.
final class NoNotifications: NotificationAsking, PushTokenAsking {
    func permission() async -> PushPermission {
        .notAsked
    }

    func ask() async -> PushPermission {
        .notAsked
    }

    func takeAllAway() {}

    func takeAway(_ name: String) {}

    func show(number: Int) {}

    func askForToken() {}

    func giveUpToken() {}
}
