//
//  RecentDirectory.swift
//  Zutto
//

/// A directory the person worked in, on this Mac or on a machine in the list, in which
/// a new workspace can start.
nonisolated struct RecentDirectory: Codable, Hashable, Sendable, Identifiable {
    /// The name of the machine it is on, or `nil` for this Mac.
    var machine: RemoteMachine.ID?

    /// Its path there, as the system tells it: absolute, with its links followed.
    var path: String

    var id: Self { self }

    init(machine: RemoteMachine.ID? = nil, path: String) {
        self.machine = machine
        self.path = path
    }
}
