//
//  PushServerState.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoPush

/// Where the phone stands with the server that passes messages on, in this run: what it is
/// being told, and how it took what it was told. What it is to know is in `PushState`.
nonisolated struct PushServerState: Equatable, Sendable {
    /// Why the server is told nothing more in this run.
    enum Stop: Equatable, Sendable {
        /// It does not take what this app says: it needs an update.
        case appIsTooOld

        /// It refused one registration after the other.
        case refused
    }

    /// The one request that is under way.
    enum Request: Equatable, Sendable {
        case register(PushRegistration, PushShared.Device)
        case end(PushShared.Device)
    }

    /// A wait before the next request.
    struct Pause: Equatable, Sendable {
        let number: Int

        /// Whether the server asked for it: then it lasts, also when the network changes or
        /// the app is back.
        let isTheServers: Bool
    }

    var request: Request?
    var pause: Pause?
    var stop: Stop?

    /// What the server is known to have been told in this run.
    var stored: PushRegistration?

    /// Whether it is to be told again, though it was told the same.
    var isOwed = false

    /// How many waits there were, which numbers them.
    var pauses = 0

    /// How many requests in a row came to nothing.
    var failures = 0

    /// How often in a row the server had another secret, and somebody else had an address.
    var wrongSecrets = 0
    var takenAddresses = 0

    /// The registrations, by their ids, whose last request had no answer: it may still
    /// arrive.
    var unanswered: Set<UUID> = []

    /// Registrations that are ended once more after a while, and those that are not tried
    /// again in this run.
    var endingAgain: Set<UUID> = []
    var givenUp: Set<UUID> = []

    /// Whether it did not answer the last request, or said that it cannot.
    var isSilent = false

    /// When each machine's agent last said that it did not know its address, by the
    /// machine's clock.
    var unknown: [Machine.ID: Int] = [:]

    /// When it was last told again for that.
    var healed: ContinuousClock.Instant?
}
