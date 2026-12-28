//
//  TerminalFailure.swift
//  ZuttoEngine
//

public import Foundation

/// Why a tab's terminal could not attach to its session, where neither the machine's connection nor the session's
/// end says it.
public nonisolated struct TerminalFailure: Hashable, Sendable {
    public let kind: Kind

    /// Whether `tryAgain()` can help.
    public let canTryAgain: Bool

    /// A sentence for it, in the app's language.
    public var explanation: LocalizedStringResource {
        switch kind {
        case .noAnswer: .engine("This tab's session does not answer.")
        case .tooManySessions: .engine("The machine's SSH server takes no more sessions on one connection.")
        case .olderVersion: .engine("This tab's session was started by an older Zutto than this app needs. Close the tab and open a new one.")
        case .thisAppTooOld: .engine("This tab's session is of a newer Zutto than this app. Update this app.")
        case .notStarted: .engine("This tab's session could not be started, or is not there.")
        case .connectionFailed: .engine("The connection to this tab's session failed.")
        }
    }

    public init(_ kind: Kind) {
        self.kind = kind

        switch kind {
        case .noAnswer, .tooManySessions, .notStarted, .connectionFailed: canTryAgain = true
        case .olderVersion, .thisAppTooOld: canTryAgain = false
        }
    }

    /// It grows: keep a `default`.
    public enum Kind: String, CaseIterable, Sendable {
        /// The session is there and said nothing, twice in a row: it may be stopped or busy.
        case noAnswer

        /// The machine's SSH server refused one more session on the connection.
        case tooManySessions

        /// The session speaks only versions of its protocol that are too old for this app.
        case olderVersion

        /// The session is newer than this app, and speaks no version that it speaks.
        case thisAppTooOld

        /// The agent could not start the session, or nothing serves it.
        case notStarted

        /// The way to the session failed otherwise.
        case connectionFailed
    }
}
