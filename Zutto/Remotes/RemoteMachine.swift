//
//  RemoteMachine.swift
//  Zutto
//

/// A machine the person listed in `remotes.json`, on which workspaces can run.
///
/// A machine is known by its name: no two in the list share one, and a workspace that
/// is kept between launches remembers its machine by it. Changing a machine's
/// destination in the file keeps it the same machine. Renaming it makes it another.
nonisolated struct RemoteMachine: Equatable, Sendable, Identifiable {
    /// What the machine is called, as the person wrote it, with no blanks around it
    /// and nothing at its start or its end that shows nothing.
    let name: String

    /// Where `ssh` connects to reach it.
    let destination: RemoteDestination

    /// Whether the machine is in use. One the person switched off stays in the list
    /// and is shown nowhere.
    let isEnabled: Bool

    /// What runs there: a Linux machine, whose `zutto-session` is its agent, or a
    /// Mac whose Zutto Agent is (`"kind": "mac"`). Either keeps the machine's
    /// workspaces and sessions as a catalog: the kind chooses only the program the
    /// agent is reached through and the wording. Another kind makes it another
    /// machine, as another destination does.
    let kind: RemoteMachineKind

    var id: String { name }

    init(name: String, destination: RemoteDestination, isEnabled: Bool, kind: RemoteMachineKind = .linux) {
        self.name = name
        self.destination = destination
        self.isEnabled = isEnabled
        self.kind = kind
    }
}

/// What a machine in `remotes.json` is, as its `kind` says.
nonisolated enum RemoteMachineKind: String, Equatable, Sendable {
    /// A Linux machine: `zutto-session` there, on the `PATH` a command run through
    /// `ssh` sees, or in `~/.local/bin`, is its agent, started by the connection.
    /// What a machine without `kind` is.
    case linux

    /// A Mac with Zutto: its Zutto Agent, reached through its link.
    case mac
}
