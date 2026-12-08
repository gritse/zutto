//
//  RemoteMachine.swift
//  Hangar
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

    /// What runs there: Hangar's model for Linux, or a Mac whose Hangar Agent keeps
    /// its workspaces and sessions (`"kind": "mac"`). Another kind makes it another
    /// machine, as another destination does.
    let kind: RemoteMachineKind

    var id: String { name }

    init(name: String, destination: RemoteDestination, isEnabled: Bool, kind: RemoteMachineKind = .linux) {
        self.name = name
        self.destination = destination
        self.isEnabled = isEnabled
        self.kind = kind
    }

    /// Whether its workspaces are its agent's catalog.
    var isMac: Bool {
        kind == .mac
    }
}

/// What a machine in `remotes.json` is, as its `kind` says.
nonisolated enum RemoteMachineKind: String, Equatable, Sendable {
    /// Hangar's model for Linux, as before 0.6: `hangar-session` on the `PATH` there
    /// starts and finds each tab's session, and the window keeps the workspaces. What
    /// a machine without `kind` is.
    case linux

    /// A Mac with Hangar: its agent keeps the workspaces and sessions, reached through
    /// its link, and every Hangar that connects shows the same.
    case mac
}
