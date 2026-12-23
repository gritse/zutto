//
//  RemotesAction.swift
//  Zutto
//

/// Everything that can happen to what the window knows of the remote machines.
nonisolated enum RemotesAction: Equatable, Sendable {
    /// The list was read: these are its machines, in its order, and what was left
    /// out of it.
    case loaded(RemoteMachineList)

    /// The list is there and could not be read.
    case loadFailed(message: String)

    /// The person changed one machine in the list.
    case changed(RemotesEdit)

    /// The change is in the file, which is read again.
    case written

    /// The change was not made, and the file is as it was.
    case writeFailed(message: String)

    /// The person read why a change was not made.
    case writeFailureDismissed
}
