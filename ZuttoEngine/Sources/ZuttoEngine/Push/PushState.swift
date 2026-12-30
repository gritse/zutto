//
//  PushState.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoPush

/// What the engine knows of telling this phone of its machines while the app is not running:
/// what the person wants and allows, what the phone keeps for it, and where it stands with
/// the server that passes messages on.
///
/// What is to be done follows from it after every action (`follow`), whatever the action
/// was, so that nothing has to be done at the right moment or is lost.
nonisolated struct PushState: Equatable, Sendable {
    /// Why the server is told nothing more in this run.
    enum Stop: Equatable, Sendable {
        /// It does not take what this app says: it needs an update.
        case appIsTooOld

        /// It refused one registration after the other.
        case refused
    }

    enum Asked: Equatable, Sendable {
        case person
        case system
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

    /// What the server is told this app is.
    var app = PushApp(identifier: "", environment: .production)

    /// Where the machines' agents hand it their messages.
    var messages = PushHost.messages

    /// What this phone is called, for the agents' logs.
    var phoneName = ""

    // MARK: What the person wants, and what is kept

    var isOn = false

    /// The states of a program they want to be told of.
    var states = PushFile.standardStates

    /// What the server was told last.
    var registered: PushFile.Registered?

    /// The registration, the keys and the addresses, as they are to be kept.
    var shared = PushShared()

    var file = PushKept<PushFile>()
    var keys = PushKept<PushShared>()

    /// What is being made.
    var isMaking = false

    /// Whether every machine is to have another address.
    var needsAddresses = false

    /// How each machine is known to have been reached as its keys were made, so that the
    /// hash that is kept with them is not made anew at every action.
    var logins: [Machine.ID: MachineRecord.Login] = [:]

    // MARK: What the person allows, and what Apple gives

    /// `nil` until the system was asked.
    var permission: PushPermission?

    /// Whether the system is to be asked what the person allows.
    var isPermissionStale = false

    /// Who is being asked for it now.
    var asking: Asked?

    /// Apple's token, as hex. In memory alone.
    var token: String?

    /// Whether Apple was asked for it since the app is in front.
    var hasAskedForToken = false

    // MARK: The server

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

    // MARK: The machines' agents

    /// Where the phone is with each.
    var agents: [Machine.ID: PushAgent] = [:]

    /// What they took last, as the file says it (`PushFile.told`).
    var told: [String: String] = [:]

    /// How many messages the person asked for, which numbers them.
    var tests = 0

    /// When each machine's agent last said that the server did not know its address, by the
    /// machine's clock.
    var unknown: [Machine.ID: Int] = [:]

    /// When the server was last told again for that.
    var healed: ContinuousClock.Instant?

    // MARK: What is seen

    /// Whether there is no network at all.
    var isOffline = false

    /// Whether the server did not answer the last request, or said that it cannot.
    var isServerSilent = false

    /// How many tabs need the person on each machine that is connected, as the lists say.
    var counted: [Machine.ID: Int] = [:]

    /// What was made of that last for the icon; `nil` when it is to be made anew.
    var numbers: PushNumbers?
}

nonisolated extension PushState {
    /// How many machines may tell a phone, for the server.
    static let limit = 64

    /// The waits after one request, two, three and more in a row that came to nothing.
    static let waits: [Duration] = [.seconds(5), .seconds(30), .seconds(120), .seconds(600)]

    /// How long after a registration was ended whose last request had no answer it is ended
    /// once more.
    static let endsAgainAfter = Duration.seconds(60)

    /// How often at most the server is told again because a machine says that it does not
    /// know the phone.
    static let healsAfter = Duration.seconds(600)

    /// How long a message the person asked for may take from the server to this phone.
    static let testLimit = Duration.seconds(30)

    /// Whether what is kept is known, so that something can be decided.
    var isRead: Bool {
        file.reading == .done && keys.reading == .done
    }

    /// Whether the keys the state has are the ones that are kept.
    var areKeysKept: Bool {
        keys.value == shared
    }

    /// Whether this phone did not keep what the person wants, or the keys for it: after the
    /// next start it may be otherwise than they see it now. Tried again when the app is back.
    var couldNotBeKept: Bool {
        file.hasFailed || keys.hasFailed
    }

    /// Has the server told again, though it was told the same. Not while it is being told:
    /// that is it.
    mutating func oweAnother() {
        if case .register = request {
            return
        }

        isOwed = true
    }
}
