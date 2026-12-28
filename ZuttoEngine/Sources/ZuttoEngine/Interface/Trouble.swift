//
//  Trouble.swift
//  ZuttoEngine
//

public import Foundation

/// Why a machine is not connected, as a value: a screen words it, or takes the
/// sentence that comes with it.
public nonisolated struct Trouble: Hashable, Sendable {
    public let kind: Kind

    /// The stage it failed at. The stages before it were done, and those after it were not begun. A phone without a
    /// key it can use fails at `.reaching`: nothing was asked of the machine.
    public let stage: ConnectionStage

    /// What the person can do about it, for a button, or `nil`.
    public let remedy: Remedy?

    /// Whether the engine tries again by itself, after waits that grow, when the network changes and at each return
    /// to the app. Otherwise only the person can go on: `tryAgain`, `refresh`, or what the remedy says.
    public let isTriedAgain: Bool

    /// The machine's own words, where it said any: what its agent refused the connection with, or what the program
    /// that reaches the agent said last. Another machine's text, in whatever language it has: one line of it, without
    /// control characters, and cut where it gets long.
    public let said: String?

    /// Whether the machine shows an Ed25519 host key where one of another kind is
    /// trusted, which is likelier an update of its SSH server than an attack.
    let isEd25519InPlaceOfAnotherKind: Bool

    /// A sentence for it, in the app's language, without a host or a user.
    public var explanation: LocalizedStringResource {
        switch kind {
        case .offline:
            .engine("This iPhone is offline.")
        case .localNetworkDenied:
            .engine("This app may not reach the local network. Allow it in Settings, under Privacy & Security, Local Network.")
        case .unknownName:
            .engine("No machine is known by this name.")
        case .noAnswer:
            stage == .login
                ? .engine("The machine answered and did not finish the login in time.")
                : .engine("The machine does not answer.")
        case .nothingListens:
            .engine("The machine answers, and nothing listens on this port.")
        case .connectionLost:
            .engine("The connection to the machine was lost.")
        case .noSSHInCommon:
            .engine("What answers on this port is no SSH server this app can speak with.")
        case .hostKeyUnknown:
            .engine("The machine shows a host key that nobody trusted yet. Compare it with the machine's own before you trust it.")
        case .hostKeyChanged:
            isEd25519InPlaceOfAnotherKind
                ? .engine("The machine shows an Ed25519 host key where a key of another kind is trusted, as after an update of its SSH server. If that is what happened, remove the machine here and add it again.")
                : .engine("The machine shows another host key than the trusted one. If it was set up anew, remove it here and add it again.")
        case .loginRefused:
            .engine("The machine does not take this iPhone's key for this user. Add the key's line to authorized_keys there.")
        case .phoneKeyUnusable:
            .engine("This iPhone's key cannot be used.")
        case .tooManySessions:
            .engine("The machine's SSH server takes no more sessions on one connection.")
        case .agentMissing:
            .engine("Zutto was not found on the machine. On a Mac, install Zutto and open it once. On Linux, install zutto-session.")
        case .agentNotRunning:
            .engine("Zutto is not running on the machine. On a Mac it runs while somebody is logged in there.")
        case .agentSilent:
            .engine("Zutto on the machine does not answer.")
        case .agentTooOld:
            .engine("Zutto on the machine is older than this app needs. Update it there.")
        case .thisAppTooOld:
            .engine("Zutto on the machine is newer than this app. Update this app.")
        case .agentFailed:
            .engine("Zutto on the machine could not be reached. It may be of another version than this app.")
        }
    }

    /// For a preview or a test: with the remedy and the stage the engine gives this kind.
    public init(_ kind: Kind, at stage: ConnectionStage? = nil, said: String? = nil, isTriedAgain: Bool = false) {
        self.init(kind, at: stage, said: said, isTriedAgain: isTriedAgain, isEd25519InPlaceOfAnotherKind: false)
    }

    init(_ kind: Kind, at stage: ConnectionStage?, said: String? = nil, isTriedAgain: Bool, isEd25519InPlaceOfAnotherKind: Bool) {
        self.kind = kind
        self.stage = stage ?? kind.usualStage
        self.remedy = kind.remedy
        self.isTriedAgain = isTriedAgain
        self.said = said.flatMap { $0.isEmpty ? nil : $0 }
        self.isEd25519InPlaceOfAnotherKind = isEd25519InPlaceOfAnotherKind
    }

    /// It grows: keep a `default`.
    public enum Kind: String, CaseIterable, Sendable {
        case offline, localNetworkDenied                  // this phone
        case unknownName, noAnswer, nothingListens, connectionLost
        case noSSHInCommon                                // not SSH, or no method both know
        case hostKeyUnknown, hostKeyChanged               // the keys are the machine's properties
        case loginRefused, phoneKeyUnusable
        case tooManySessions                              // the server takes no more on one connection
        case agentMissing, agentNotRunning, agentSilent, agentTooOld, agentFailed, thisAppTooOld
    }
}

nonisolated extension Trouble.Kind {
    var usualStage: ConnectionStage {
        switch self {
        case .offline, .localNetworkDenied, .unknownName, .noAnswer, .nothingListens, .connectionLost, .noSSHInCommon:
            .reaching
        case .hostKeyUnknown, .hostKeyChanged:
            .hostKey
        case .loginRefused, .phoneKeyUnusable:
            .login
        case .tooManySessions, .agentMissing, .agentNotRunning, .agentSilent, .agentTooOld, .agentFailed, .thisAppTooOld:
            .agent
        }
    }

    var remedy: Remedy? {
        switch self {
        case .offline, .unknownName, .noAnswer, .nothingListens, .connectionLost:
            .tryAgain
        case .localNetworkDenied:
            .openSettings
        case .noSSHInCommon:
            .editMachine
        case .hostKeyUnknown, .hostKeyChanged:
            .compareHostKey
        case .loginRefused, .phoneKeyUnusable:
            .showPhoneKey
        case .tooManySessions, .agentNotRunning, .agentSilent, .agentFailed:
            .tryAgain
        case .agentMissing, .agentTooOld:
            .updateThere
        case .thisAppTooOld:
            .updateThisApp
        }
    }
}
