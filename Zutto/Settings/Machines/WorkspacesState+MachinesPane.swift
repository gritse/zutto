//
//  WorkspacesState+MachinesPane.swift
//  Zutto
//

nonisolated extension WorkspacesState {
    /// What the settings window's Machines tab shows.
    var machinesPane: MachinesPane {
        let machines = remotes.machines.enumerated().map { place, machine in
            let header = header(of: machine)
            let greeting = catalog.machines[.machine(machine.id)]?.greeting

            return ListedMachine(
                machine: machine,
                header: header,
                version: machine.isEnabled && header.status == .ready ? greeting?.versionText : nil,
                canMoveUp: place > 0,
                canMoveDown: place + 1 < remotes.machines.count
            )
        }

        return MachinesPane(machines: machines, notice: remotesNotice)
    }
}
