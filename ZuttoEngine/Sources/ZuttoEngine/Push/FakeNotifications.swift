//
//  FakeNotifications.swift
//  ZuttoEngine
//

internal import Foundation

/// Notifications that a test or a made-up store plays: the person's answer, Apple's token, and
/// the number on the icon.
final class FakeNotifications: NotificationAsking, PushTokenAsking {
    /// Hands the answer to the store, as the app's delegate does.
    var onToken: (Data?) -> Void = { _ in }

    /// What the system says, and what the person answers when they are asked.
    var allowed = PushPermission.notAsked
    var answer = PushPermission.allowed

    /// What Apple gives; `nil` when it gives none.
    var token: Data? = Data([0xAB, 0x01])

    /// Whether Apple says nothing at all, as without a network.
    var saysNothing = false

    /// How often each was asked for.
    private(set) var asked = 0
    private(set) var looked = 0
    private(set) var tokensAsked = 0
    private(set) var tokensGivenUp = 0
    private(set) var takenAway = 0

    /// The names of those that were taken away one by one, in order.
    private(set) var takenAwayByName: [String] = []

    /// Every number the icon got, in order.
    private(set) var numbers: [Int] = []

    func permission() async -> PushPermission {
        looked += 1

        return allowed
    }

    func ask() async -> PushPermission {
        asked += 1

        if allowed == .notAsked {
            allowed = answer
        }

        return allowed
    }

    func takeAllAway() {
        takenAway += 1
    }

    func takeAway(_ name: String) {
        takenAwayByName.append(name)
    }

    func show(number: Int) {
        numbers.append(number)
    }

    func askForToken() {
        tokensAsked += 1

        if !saysNothing {
            onToken(token)
        }
    }

    func giveUpToken() {
        tokensGivenUp += 1
    }
}
