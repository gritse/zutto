//
//  RemotesReducer.swift
//  Zutto
//

/// Applies an action to what the window knows of the remote machines. The workspaces
/// reducer hands these actions on to it, and decides itself when the list is read:
/// when the window first appears, and when the person asks for the settings again.
///
/// A list that could not be read takes no machine away. At launch there are none yet.
/// Later the machines read before stay, so that a slip in the file does not pull them
/// from under the workspaces that run on them.
///
/// A change the person made goes to the file, and the machines are those the file has
/// then: nothing here changes them before it was written and read again.
///
/// - Returns: The effects, the machines that stopped being ones a workspace can run on,
///   as they were, and those that started being so, as they are now. A machine is one while
///   the list has it and the person has not switched it off. One whose destination
///   changed is in both: the machine as it was is gone, and the one that is reached
///   elsewhere is back. What that means for the workspaces is for the window to say.
@discardableResult
nonisolated func remotesReduce(
    remotes: inout RemotesState,
    action: RemotesAction
) -> (effects: [RemotesEffect], gone: [RemoteMachine], back: [RemoteMachine]) {
    switch action {
    case .loaded(let list):
        let before = remotes.offered

        remotes.machines = list.machines
        remotes.problems = list.problems
        remotes.failure = nil

        let after = remotes.offered

        return ([], before.filter { !after.contains($0) }, after.filter { !before.contains($0) })

    case .loadFailed(let message):
        remotes.failure = message

    case .changed(let edit):
        return (edit.isValid ? [.write(edit)] : [], [], [])

    case .changeConfirmed:
        guard let question = remotes.question else {
            return ([], [], [])
        }

        remotes.question = nil

        return ([.write(question.edit)], [], [])

    case .changeDeclined:
        remotes.question = nil

    case .written:
        return ([.load], [], [])

    // The file may say something else by now than the window shows.
    case .writeFailed(let message):
        remotes.writeFailure = message

        return ([.load], [], [])

    case .writeFailureDismissed:
        remotes.writeFailure = nil
    }

    return ([], [], [])
}
