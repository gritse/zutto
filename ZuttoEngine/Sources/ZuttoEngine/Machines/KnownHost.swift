//
//  KnownHost.swift
//  ZuttoEngine
//

/// A host key the person trusted, kept whole for the place it was shown at. Machines
/// listed at one place share it.
nonisolated struct KnownHost: Equatable, Sendable {
    var host: String
    var port: Int

    /// The key as a line of `known_hosts` has it after the name: `ssh-ed25519 AAAA…`.
    var key: String

    var place: HostPlace {
        HostPlace(host: host, port: port)
    }
}
