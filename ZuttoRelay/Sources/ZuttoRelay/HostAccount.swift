//
//  HostAccount.swift
//  Zutto
//

/// What a machine's list of accounts says of the user a session runs as.
public nonisolated struct HostAccount: Equatable, Sendable {
    /// The login name.
    public var name: String

    /// The home folder.
    var home: String

    /// The shell the account logs in with.
    var shell: String
}
