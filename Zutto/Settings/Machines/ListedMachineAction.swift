//
//  ListedMachineAction.swift
//  Zutto
//

/// What the person does to a machine in its row of the Machines pane.
nonisolated enum ListedMachineAction: Equatable, Sendable {
    case showDetails
    case reconnect
    case logIn
    case setEnabled(Bool)
    case remove

    /// Before the machine above it, or after the one below.
    case moveUp
    case moveDown
}
