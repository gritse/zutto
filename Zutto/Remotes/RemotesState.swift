//
//  RemotesState.swift
//  Zutto
//

/// What the window knows of the remote machines the person listed.
nonisolated struct RemotesState: Equatable, Sendable {
    /// Every machine that was read, in the order the list has them, with those the
    /// person switched off.
    var machines: [RemoteMachine] = []

    /// What was left out of the list the last time it was read, in the order it was
    /// come across. A list that could not be read at all says so in `failure`, and
    /// leaves these as they were.
    var problems: [RemoteMachineProblem] = []

    /// Why the list could not be read the last time it was, in words, or `nil` when it
    /// was read. The machines are then those read before.
    var failure: String?

    /// The question before a change that takes something away, until it is answered.
    var question: RemotesQuestion?

    /// Why the last change of the list was not made, until the person read it. One asked
    /// for in the settings window is told there (`SettingsState.failure`).
    var writeFailure: String?

    /// The machines a workspace can be made on, and whose workspaces run: all but
    /// those the person switched off. This is the one place that decides what
    /// switching a machine off does.
    var offered: [RemoteMachine] {
        machines.filter(\.isEnabled)
    }

    /// The machine of this name, switched off or not, or `nil` when the list has none.
    func machine(named name: RemoteMachine.ID) -> RemoteMachine? {
        machines.first { $0.id == name }
    }
}
