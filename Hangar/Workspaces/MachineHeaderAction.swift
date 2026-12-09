//
//  MachineHeaderAction.swift
//  Hangar
//

/// What the person does to one machine, on its header in the sidebar.
nonisolated enum MachineHeaderAction: Equatable, Sendable {
    /// The person asked for a workspace on the machine, on its header or in New
    /// Workspace On. With `workspace-inherit-working-directory` its shell starts in
    /// the directory of the selected tab when that is on the machine, and otherwise
    /// of the tab there selected most recently, or of its first workspace with a tab
    /// when none was selected yet; at home without one, and always on a Linux machine.
    case newWorkspace

    /// The person asked to try every tab on the machine again that said it lost its
    /// session there, or could not start one.
    case reconnect

    /// The person asked to log in to the machine in a terminal, where `ssh` can ask
    /// them for a password, a passphrase or about the machine's key.
    case logIn

    /// The person collapsed the machine's group in the sidebar, which leaves its
    /// header alone in sight, or expanded it again. The keyboard goes back to the
    /// terminal in front.
    case setExpanded(Bool)
}
