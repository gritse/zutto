//
//  UnreachedMachines.swift
//  Zutto
//

import ZuttoEngine

/// The machines that could not be reached and were not connected since, whose lists are
/// greyed out. Trying one again does not take it out: only that it is connected does. One
/// that was connected and is only being connected to again is none of them, so that the
/// list does not blink at every return to the app.
struct UnreachedMachines: Equatable {
    private var ids: Set<Machine.ID> = []

    mutating func note(_ standings: [Machine.ID: Standing]) {
        for (id, standing) in standings {
            switch standing {
            case .troubled: ids.insert(id)
            case .connected: ids.remove(id)
            case .connecting, .updating: break
            }
        }
    }

    func contains(_ machine: Machine.ID) -> Bool {
        ids.contains(machine)
    }
}
