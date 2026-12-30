//
//  PushTap.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoPush

/// A notification the person tapped. As the app starts for it the system tells of the same tap
/// twice, with the first scene and to the delegate: it is one by what it came with and when.
nonisolated struct PushTap: Equatable, Sendable {
    /// `nil` when it came with nothing a machine sends.
    let envelope: PushEnvelope?

    /// When the notification arrived.
    let arrived: Date
}
