//
//  MachinesPane.swift
//  Zutto
//

import Foundation

/// What the Machines pane shows: every machine of the file, in its order, and what is
/// wrong with the file.
nonisolated struct MachinesPane: Equatable, Sendable {
    var machines: [ListedMachine] = []
    var notice: RemotesNotice?

    /// The change that puts the machines at these places before the one at `target`, or
    /// after the last: one is dragged at a time.
    func edit(moving places: IndexSet, to target: Int) -> RemotesEdit? {
        guard let place = places.first, machines.indices.contains(place), let last = machines.last else {
            return nil
        }

        return .move(machines[place].id, target < machines.count ? .before(machines[target].id) : .after(last.id))
    }

    /// The change that puts a machine one place up or down, or `nil` at the end.
    func edit(moving id: ListedMachine.ID, by step: Int) -> RemotesEdit? {
        guard let place = machines.firstIndex(where: { $0.id == id }), machines.indices.contains(place + step) else {
            return nil
        }

        let other = machines[place + step].id

        return .move(id, step < 0 ? .before(other) : .after(other))
    }
}
