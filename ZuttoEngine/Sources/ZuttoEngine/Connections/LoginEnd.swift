//
//  LoginEnd.swift
//  ZuttoEngine
//

internal import ZuttoSSH

/// How a login ended.
nonisolated enum LoginEnd: Equatable, Sendable {
    /// The machine took it. The connection was ended again.
    case loggedIn

    /// Why it did not work, as `ZuttoSSH` says it.
    case failed(SSHTrouble)

    /// There was no key to log in with, so nothing was asked of the machine.
    case noKey
}
