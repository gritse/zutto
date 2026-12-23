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

    /// Whether the file lists no machine. One that could not be read does not say.
    var hasNoMachines: Bool {
        machines.isEmpty && notice?.failure == nil
    }

    /// What the sheet of a machine begins with, or of a new one.
    func draft(of machine: RemoteMachine? = nil) -> MachineDraft {
        MachineDraft(of: machine, among: machines.map(\.machine))
    }

    /// The change that puts the machines at these places before the one at `target`, or
    /// after the last: one is dragged at a time.
    func edit(moving places: IndexSet, to target: Int) -> RemotesEdit? {
        guard let place = places.first, machines.indices.contains(place) else {
            return nil
        }

        return .move(machines[place].id, before: id(at: target))
    }

    /// The change that puts a machine one place up or down, or `nil` at the end.
    func edit(moving id: ListedMachine.ID, by step: Int) -> RemotesEdit? {
        guard let place = machines.firstIndex(id: id), machines.indices.contains(place + step) else {
            return nil
        }

        // Down is before the machine after the next.
        return .move(id, before: self.id(at: step < 0 ? place + step : place + step + 1))
    }

    /// The machine at a place, or `nil` after the last.
    private func id(at place: Int) -> ListedMachine.ID? {
        machines.indices.contains(place) ? machines[place].id : nil
    }
}
