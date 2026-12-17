//
//  WorkspacesState+CatalogColors.swift
//  Zutto
//

import ZuttoRelay

// The colors in effect, as the agents are told them (`CatalogSettings.colors`): a tab
// of a catalog that no view shows is not connected, or has no view to tell its session
// a new appearance or theme, so its agent hands them to its holder, which takes them
// while no window is there. This Mac's agent has them with its settings, at every
// connection (`follow`); a machine's in the list has them alone, at every connection too;
// both have them again whenever they change, also while the window runs.

nonisolated extension WorkspacesState {
    /// Takes the colors a terminal is styled with now, and tells them to every agent
    /// that answers, when they are other ones than before.
    mutating func takeColorsInEffect(_ colors: WindowColors) -> [WorkspacesEffect] {
        guard colors != windowColors else {
            return []
        }

        windowColors = colors

        let ready = catalog.machines.filter { $0.value.phase == .ready }.keys
        let machines = ready.compactMap(\.remoteName).sorted().map(CatalogMachine.machine)
        var effects: [WorkspacesEffect] = []

        if ready.contains(.thisMac) {
            effects.append(.catalog(.send(.thisMac, MachineCatalog.settings(of: config, colors: colors))))
        }

        return effects + machines.map { .catalog(.send($0, MachineCatalog.settings(colors: colors))) }
    }

    /// Tells a machine in the list whose agent answers now the colors in effect, once
    /// they are known.
    func tellColors(toMachine machine: CatalogMachine) -> [WorkspacesEffect] {
        guard machine != .thisMac, let windowColors else {
            return []
        }

        return [.catalog(.send(machine, MachineCatalog.settings(colors: windowColors)))]
    }
}
