//
//  ListedMachineAction.swift
//  Zutto
//

/// What the person does to a machine in its row of the Machines pane, beside switching it
/// on and off.
nonisolated enum ListedMachineAction: Equatable, Sendable {
    case edit
    case reconnect
    case logIn

    /// Before the machine above it, or after the one below.
    case moveUp
    case moveDown
}
