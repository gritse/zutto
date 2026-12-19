//
//  AgentUpdateNotice.swift
//  Zutto
//

/// The alert that machines in the list need this version of Zutto too: the machines
/// whose agents were refused as older than this Zutto (`CatalogTrouble.olderVersion`,
/// `.tooOld`), shown once in a run, once every machine had its first answer
/// (`WorkspacesState.agentUpdateNoticeToShow`). It asks nothing: their sessions run on,
/// and their workspaces are back once each is updated.
nonisolated struct AgentUpdateNotice: Equatable, Sendable {
    /// A machine to update, and what that takes there.
    nonisolated struct Machine: Identifiable, Equatable, Sendable {
        /// Its name in the list.
        let name: String

        /// Its kind: a Mac takes Zutto, a Linux machine `zutto-session`.
        let kind: RemoteMachineKind

        var id: String { name }
    }

    /// The machines, in the order they were refused.
    var machines: [Machine] = []

    /// Adds a machine that is not in it yet.
    mutating func add(_ machine: Machine) {
        if !machines.contains(where: { $0.id == machine.id }) {
            machines.append(machine)
        }
    }
}
