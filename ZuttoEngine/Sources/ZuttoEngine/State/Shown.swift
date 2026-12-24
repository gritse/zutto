//
//  Shown.swift
//  ZuttoEngine
//

/// What the store's objects say, as plain values made from the state. `Showing`
/// compares one with the one before and writes what differs. What happened is in the
/// state as it was said; here it becomes what a screen is told.
nonisolated struct Shown: Equatable, Sendable {
    var storage = Storage.ready
    var phoneKey = PhoneKey.making

    /// The machines, in the order they were added.
    var order: [Machine.ID] = []

    var machines: [Machine.ID: MachineShown] = [:]

    init() {}

    init(_ state: MobileState) {
        storage = state.machines.storage
        phoneKey = PhoneKey(state.machines.phoneKey)
        order = state.machines.records.map(\.id)

        for record in state.machines.records {
            machines[record.id] = MachineShown(record, in: state)
        }
    }
}
