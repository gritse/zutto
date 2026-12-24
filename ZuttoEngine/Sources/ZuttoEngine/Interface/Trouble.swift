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
        }
    }

    /// For a preview or a test: with the remedy and the stage the engine gives this kind.
    public init(_ kind: Kind, at stage: ConnectionStage? = nil) {
        self.init(kind, at: stage, isEd25519InPlaceOfAnotherKind: false)
    }

    init(_ kind: Kind, at stage: ConnectionStage?, isEd25519InPlaceOfAnotherKind: Bool) {
        self.kind = kind
        self.stage = stage ?? kind.usualStage
        self.remedy = kind.remedy
        self.isEd25519InPlaceOfAnotherKind = isEd25519InPlaceOfAnotherKind
    }

    /// It grows: keep a `default`.
    public enum Kind: String, CaseIterable, Sendable {
        case offline, localNetworkDenied                  // this phone
        case unknownName, noAnswer, nothingListens, connectionLost
        case noSSHInCommon                                // not SSH, or no method both know
        case hostKeyUnknown, hostKeyChanged               // the keys are the machine's properties
        case loginRefused, phoneKeyUnusable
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
        }
    }
}
