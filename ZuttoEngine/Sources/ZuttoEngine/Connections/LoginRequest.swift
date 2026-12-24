//
//  LoginRequest.swift
//  ZuttoEngine
//

/// One login to ask of a machine. The host key that is kept for its place is no part
/// of it: whoever logs in asks for that key when the login is made.
nonisolated struct LoginRequest: Equatable, Sendable {
    let machine: Machine.ID

    /// Its number, which its answer names.
    let attempt: Int

    let host: String
    let port: Int
    let user: String

    /// Where its SSH server is, which is what a host key is kept for.
    var place: HostPlace {
        HostPlace(host: host, port: port)
    }
}
