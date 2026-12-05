//
//  RemotesReducer.swift
//  Hangar
//

/// Applies an action to what the window knows of the remote machines. The workspaces
/// reducer hands these actions on to it, and decides itself when the list is read:
/// when the window first appears, and when the person asks for the settings again.
///
/// A list that could not be read takes no machine away. At launch there are none yet.
/// Later the machines read before stay, so that a slip in the file does not pull them
/// from under the workspaces that run on them.
nonisolated func remotesReduce(remotes: inout RemotesState, action: RemotesAction) {
    switch action {
    case .loaded(let machines):
        remotes.machines = machines
        remotes.failure = nil

    case .loadFailed(let message):
        remotes.failure = message
    }
}
