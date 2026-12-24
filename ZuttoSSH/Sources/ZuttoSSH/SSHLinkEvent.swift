//
//  SSHLinkEvent.swift
//  Zutto
//

/// What happens to a connection under its programs.
public enum SSHLinkEvent: Equatable, Sendable {
    /// The system says the connection's network does not carry data now. Nothing
    /// ended: it may carry again.
    case notUsable

    /// The system says it carries again.
    case usable

    /// The connection is over, and every program on it. Nothing follows.
    case ended(SSHLinkEnd)
}
