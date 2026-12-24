//
//  SSHTrouble.swift
//  Zutto
//

/// Why a machine could not be reached or logged in to, or a program not be run there.
/// A value: whoever shows it to a person words it.
public enum SSHTrouble: Error, Equatable, Sendable {
    /// The system has no network to try.
    case offline

    /// The system does not let this app reach the local network, and says exactly
    /// that.
    case localNetworkDenied

    /// No address is known for the host's name.
    case unknownName

    /// Nothing answered at the address within the limit.
    case noAnswer

    /// The machine answered and nothing listens on the port.
    case refused

    /// Something took the connection, and what it sent is not SSH as the library
    /// knows it.
    case notSSH

    /// The two have no way in common to exchange keys, to prove the machine's
    /// identity, to encrypt, or to authenticate messages.
    case nothingInCommon

    /// No host key was kept for the machine: the one it showed. No login was asked of
    /// it, so neither the user's name nor the key was sent.
    case unknownHostKey(SSHHostKey)

    /// The machine showed another host key than the kept one. No login was asked of
    /// it.
    case otherHostKey(shown: SSHHostKey, kept: SSHHostKey)

    /// The machine does not take the key for the user.
    case loginRefused

    /// The key did not sign what the login needs signed, so no login was asked of the
    /// machine: the key is gone, locked, or refuses this use. Trying again changes
    /// nothing until the key does.
    ///
    /// The SSH library does not say that it was the key: this is every error from
    /// when the key is offered until the machine answers that is neither the
    /// library's nor the network's. It is shown with a key of a Mac's Secure Enclave
    /// that needs the person and may not ask; what an iPhone's key says when the
    /// phone is locked is not.
    case keyCannotSign

    /// The machine took the connection and did not finish the login within the limit.
    case tooSlow

    /// The connection is there, and the machine takes no more programs on it.
    case channelRefused

    /// The machine took the channel and refused to run the command in it.
    case commandRefused

    /// The connection is there, and the machine did not say that the program runs: no
    /// answer came within the limit, or the request for it could not leave.
    case programNotStarted

    /// The connection ended.
    case ended(SSHLinkEnd)

    /// Whoever asked went away before it was done: the task was cancelled. Nothing is
    /// left of what was asked for, neither a connection nor a program.
    case cancelled

    /// The trouble's kind as a word, without what it carries.
    var kind: String {
        switch self {
        case .offline: "offline"
        case .localNetworkDenied: "localNetworkDenied"
        case .unknownName: "unknownName"
        case .noAnswer: "noAnswer"
        case .refused: "refused"
        case .notSSH: "notSSH"
        case .nothingInCommon: "nothingInCommon"
        case .unknownHostKey: "unknownHostKey"
        case .otherHostKey: "otherHostKey"
        case .loginRefused: "loginRefused"
        case .keyCannotSign: "keyCannotSign"
        case .tooSlow: "tooSlow"
        case .channelRefused: "channelRefused"
        case .commandRefused: "commandRefused"
        case .programNotStarted: "programNotStarted"
        case .ended: "ended"
        case .cancelled: "cancelled"
        }
    }
}
