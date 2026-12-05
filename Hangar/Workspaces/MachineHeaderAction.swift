//
//  MachineHeaderAction.swift
//  Hangar
//

/// What the person does to one machine, on its header in the sidebar.
nonisolated enum MachineHeaderAction: Equatable, Sendable {
    /// The person asked for a workspace on the machine.
    case newWorkspace

    /// The person asked to try every tab on the machine again that said it lost its
    /// session there, or could not start one.
    case reconnect

    /// The person asked to log in to the machine in a terminal, where `ssh` can ask
    /// them for a password, a passphrase or about the machine's key.
    case logIn
}
