//
//  PushServing.swift
//  ZuttoEngine
//

internal import ZuttoPush

/// The server that passes messages on, or one a test plays. It throws nothing: whatever
/// happens is an answer.
nonisolated protocol PushServing: Sendable {
    /// Makes what the server knows of a registration equal to this, or makes the
    /// registration.
    func register(_ registration: PushRegistration, as device: PushShared.Device) async -> PushServerAnswer

    /// Ends a registration: the machines that had an address in it are told so.
    func end(_ device: PushShared.Device) async -> PushServerAnswer
}
