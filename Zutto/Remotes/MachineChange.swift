//
//  MachineChange.swift
//  Zutto
//

/// What the person changed of one machine in `remotes.json`: the fields that say
/// something. The others stay as the file has them.
nonisolated struct MachineChange: Equatable, Sendable {
    var name: String?
    var destination: RemoteDestination?
    var kind: RemoteMachineKind?
    var isEnabled: Bool?
}

nonisolated extension RemoteMachine {
    /// The machine with a change made to it.
    func changed(by change: MachineChange) -> RemoteMachine {
        RemoteMachine(
            name: change.name ?? name,
            destination: change.destination ?? destination,
            isEnabled: change.isEnabled ?? isEnabled,
            kind: change.kind ?? kind
        )
    }
}
