//
//  ConnectionsEffect.swift
//  ZuttoEngine
//

/// Side effects of logging in to machines.
nonisolated enum ConnectionsEffect: Equatable, Sendable {
    /// Log in to a machine, and end the connection again. The answer comes back as
    /// `loginEnded`, with the request's number.
    case logIn(LoginRequest)

    /// Give up the login with this number. Whatever it still answers is dropped.
    case giveUp(attempt: Int)
}
