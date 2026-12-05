//
//  HostAccount.swift
//  Hangar
//

/// What a machine's list of accounts says of the user a session runs as.
nonisolated struct HostAccount: Equatable, Sendable {
    /// The login name.
    var name: String

    /// The home folder.
    var home: String

    /// The shell the account logs in with.
    var shell: String
}
