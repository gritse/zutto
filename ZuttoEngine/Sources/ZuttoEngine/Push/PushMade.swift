//
//  PushMade.swift
//  ZuttoEngine
//

internal import ZuttoPush

/// What was made of what was to be made (`PushMaking`).
nonisolated struct PushMade: Equatable, Sendable {
    var device: PushShared.Device?
    var addresses: [Machine.ID: PushSecret] = [:]

    /// Each still without the machine's name, which the state has.
    var machines: [PushShared.Machine] = []
}
