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

    var id: String { name }
}
