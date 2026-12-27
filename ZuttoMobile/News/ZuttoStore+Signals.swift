//
//  ZuttoStore+Signals.swift
//  Zutto
//

import ZuttoEngine

extension ZuttoStore {
    /// The tabs that show one of these signals, in the list's order, of the machines whose
    /// list is known and that are in no trouble: those `tabsWithNews` and `counts` are of. A
    /// machine that is listed under two names is in it once.
    func tabs(showing signals: Set<TabSignal>) -> [WorkspaceTab] {
        var taken: Set<Machine.ID> = []

        return machines
            .filter { machine in
                machine.trouble == nil && !machine.isListFromBefore && machine.workspaces != nil
                    && taken.insert(machine.sameAs ?? machine.id).inserted
            }
            .flatMap { $0.workspaces ?? [] }
            .flatMap(\.tabs)
            .filter { $0.signal.map(signals.contains) == true }
    }
}
