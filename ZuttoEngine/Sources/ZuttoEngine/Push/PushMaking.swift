//
//  PushMaking.swift
//  ZuttoEngine
//

/// What is to be made new, all of it random, which is why the state does not make it.
nonisolated struct PushMaking: Equatable, Sendable {
    /// Whether another registration.
    var device = false

    /// The machines that get another address, and keep their keys.
    var addresses: [Machine.ID] = []

    /// The machines that get keys and an address.
    var machines: [MachineRecord] = []

    var isNothing: Bool {
        !device && addresses.isEmpty && machines.isEmpty
    }
}
