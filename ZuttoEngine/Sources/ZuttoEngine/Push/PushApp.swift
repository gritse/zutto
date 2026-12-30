//
//  PushApp.swift
//  ZuttoEngine
//

/// What the server has to know of this app, to reach it through Apple.
nonisolated struct PushApp: Equatable, Sendable {
    /// Its bundle identifier.
    var identifier: String

    var environment: PushEnvironment
}
