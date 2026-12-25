//
//  ConnectionRequest.swift
//  ZuttoEngine
//

/// The connection to keep for a machine. The host key that is kept for its place is
/// no part of it: whoever makes a link asks for that key when the link is made.
nonisolated struct ConnectionRequest: Equatable, Sendable {
    let machine: Machine.ID

    /// The connection's number, which its reports name.
    let connection: Int

    let host: String
    let port: Int
    let user: String

    /// Where its SSH server is, which is what a host key is kept for.
    var place: HostPlace {
        HostPlace(host: host, port: port)
    }
}
