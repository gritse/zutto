//
//  SSHLinkEnd.swift
//  Zutto
//

/// Why a connection is over.
public enum SSHLinkEnd: Equatable, Sendable {
    /// It was closed here, or nothing held it any more.
    case closedHere

    /// The machine ended it and gave no reason that reached us: its SSH server was
    /// stopped or restarted, it gave the connection up, or it refuses this address.
    case machineClosed

    /// It broke: the kind of error the SSH library said, or the system's words for
    /// its own, cut to 200 characters. Nothing in it is a host, a user, a key, what
    /// was sent, or a text of the machine's choosing.
    case broke(String)
}
