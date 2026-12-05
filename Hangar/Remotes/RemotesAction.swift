//
//  RemotesAction.swift
//  Hangar
//

/// Everything that can happen to what the window knows of the remote machines.
nonisolated enum RemotesAction: Equatable, Sendable {
    /// The list was read: these are its machines, in its order, and what was left
    /// out of it.
    case loaded(RemoteMachineList)

    /// The list is there and could not be read.
    case loadFailed(message: String)
}
