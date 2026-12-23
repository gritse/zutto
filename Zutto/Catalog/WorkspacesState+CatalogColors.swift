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
// A Linux machine is also told whether its shells are started with the script that
// names their tabs (`shell-integration`), as it has no Zutto of its own to say so:
// when it connects, and when this Mac's config changes that setting, and at no other
// time. Whichever Zutto told last wins there, so a change of the colors alone, as the
// appearance going from light to dark, must not say it again: it would undo what the
// person chose on another Mac without anyone changing anything here. A Mac in the
// list follows its own Zutto's config.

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

        // The colors alone, to a Linux machine too: how its shells start did not change.
        return effects + readyMachines.map { .catalog(.send($0, MachineCatalog.settings(colors: colors))) }
    }

    /// Tells a machine in the list whose agent answers from now on what it is told of
    /// this Mac's settings as it connects: the colors in effect, once they are known,
    /// and a Linux machine how its shells are started, known or not.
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

    /// Tells every Linux machine whose agent answers how its shells are started, and
    /// that alone, after the config changed it.
    func tellLinuxMachinesHowShellsStart() -> [WorkspacesEffect] {
        readyMachines
            .filter { $0.remoteName.flatMap(remotes.machine(named:))?.kind == .linux }
            .map { .catalog(.send($0, MachineCatalog.settings(ofLinuxMachineWith: config, colors: nil))) }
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
