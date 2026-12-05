//
//  MachineHeaderAction.swift
//  Hangar
//

/// What the person does to one machine, on its header in the sidebar.
nonisolated enum MachineHeaderAction: Equatable, Sendable {
    /// The person asked for a workspace on the machine.
    case newWorkspace
}
