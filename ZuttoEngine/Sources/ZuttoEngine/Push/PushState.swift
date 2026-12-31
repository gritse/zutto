//
//  PushState.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoProtocol
internal import ZuttoPush

/// What the engine knows of telling this phone of its machines while the app is not running:
/// what the person wants and allows, what the phone keeps for it, and where it stands with
/// the server that passes messages on.
///
/// What is to be done follows from it after every action (`follow`), whatever the action
/// was, so that nothing has to be done at the right moment or is lost.
nonisolated struct PushState: Equatable, Sendable {
    enum Asked: Equatable, Sendable {
        case person
        case system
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

    /// By which rules the machines' agents decide when, if somebody changed them.
    var rules: CatalogPushRules?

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

    /// Whether Apple refused it, or said nothing for a while, and gave none since.
    var isAppleSilent = false

    /// How often Apple was asked, which numbers the waits for its answer, and how often in a
    /// row to no avail.
    var tokensAsked = 0
    var tokenFailures = 0

    /// Where the phone stands with the server.
    var server = PushServerState()

    // MARK: The machines' agents

    /// Where the phone is with each.
    var agents: [Machine.ID: PushAgent] = [:]

    /// What they took last, as the file says it (`PushFile.told`).
    var told: [String: PushFile.Told] = [:]

    /// Whether the agent that was told of this phone under this id is from before the rules, as it
    /// said on the connection there is.
    func knowsNoRules(_ phone: UUID) -> Bool {
        shared.machines.first { $0.phone == phone }.map { client.said[Machine.ID(rawValue: $0.machine)]?.isRefused == true } == true
    }

    /// What the machines wrote down of it, where the person wanted to read that.
    var logs: [Machine.ID: PushLogAsked] = [:]

    /// How many messages the person asked for, which numbers them.
    var tests = 0

    /// What this app says of itself to each.
    var client = PushClient()

    /// What the person taps and looks at.
    var taps = PushTaps()

    // MARK: What is seen

    /// Whether there is no network at all.
    var isOffline = false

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

    /// How long Apple's token is waited for before Apple is asked again, the first time, the
    /// second and later.
    static let tokenWaits: [Duration] = [.seconds(30), .seconds(120), .seconds(600)]

    /// How long a machine's agent goes on telling a phone that no longer asks it to. Behind that
    /// it counts as told nothing. In milliseconds; the agent's own limit.
    static let toldLimit = 60 * 24 * 3_600_000

    /// How long after a registration was ended whose last request had no answer it is ended
    /// once more.
    static let endsAgainAfter = Duration.seconds(60)

    /// How often at most the server is told again because a machine says that it does not
    /// know the phone.
    static let healsAfter = Duration.seconds(600)

    /// How long a message the person asked for may take from the server to this phone.
    static let testLimit = Duration.seconds(30)

    /// The rules the agents are handed: always whole, so that other usual ones need another app
    /// and no other agent.
    var usedRules: CatalogPushRules {
        rules ?? .usual
    }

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

    /// Lets go of what Apple was asked: nobody waits for an answer any more, and what it
    /// failed to give before counts no more.
    mutating func stopWaitingForToken() {
        tokensAsked += 1
        tokenFailures = 0
    }

    /// Has the server told again, though it was told the same. Not while it is being told:
    /// that is it.
    mutating func oweAnother() {
        if case .register = server.request {
            return
        }

        server.isOwed = true
    }
}
