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
//
// A Linux machine is told with them whether its shells are started with the script
// that names their tabs (`shell-integration`), as it has no Zutto of its own to say
// so, at every connection and when this Mac's config changes it: whichever Zutto told
// last wins, as with the colors. A Mac in the list follows its own Zutto's config.

nonisolated extension WorkspacesState {
    /// Takes the colors a terminal is styled with now, and tells them to every agent
    /// that answers, when they are other ones than before.
    mutating func takeColorsInEffect(_ colors: WindowColors) -> [WorkspacesEffect] {
        guard colors != windowColors else {
            return []
        }

        windowColors = colors

        var effects: [WorkspacesEffect] = []

        if catalog.machines[.thisMac]?.phase == .ready {
            effects.append(.catalog(.send(.thisMac, MachineCatalog.settings(of: config, colors: colors))))
        }

        return effects + readyMachines.flatMap(tellSettings(toMachine:))
    }

    /// Tells a machine in the list whose agent answers now what it is told of this
    /// Mac's settings: the colors in effect, once they are known, and a Linux machine
    /// how its shells are started, known or not.
    func tellSettings(toMachine machine: CatalogMachine) -> [WorkspacesEffect] {
        guard let name = machine.remoteName else {
            return []
        }

        if remotes.machine(named: name)?.kind == .linux {
            return [.catalog(.send(machine, MachineCatalog.settings(ofLinuxMachineWith: config, colors: windowColors)))]
        }

        guard let windowColors else {
            return []
        }

        return [.catalog(.send(machine, MachineCatalog.settings(colors: windowColors)))]
    }

    /// Tells every Linux machine whose agent answers how its shells are started, after
    /// the config changed that.
    func tellLinuxMachinesHowShellsStart() -> [WorkspacesEffect] {
        readyMachines
            .filter { $0.remoteName.flatMap(remotes.machine(named:))?.kind == .linux }
            .flatMap(tellSettings(toMachine:))
    }

    /// The machines in the list whose agents answer, by name.
    private var readyMachines: [CatalogMachine] {
        catalog.machines
            .filter { $0.value.phase == .ready }
            .keys
            .compactMap(\.remoteName)
            .sorted()
            .map(CatalogMachine.machine)
    }
}
