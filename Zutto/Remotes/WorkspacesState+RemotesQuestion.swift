//
//  WorkspacesState+RemotesQuestion.swift
//  Zutto
//

// Asking before a change of the list of machines that takes something away. Whether a
// machine's sessions outlive Zutto's connection is what its agent said last: a question that
// turns out needless costs a click, and sessions that end cost work.

nonisolated extension WorkspacesState {
    /// Makes a change the person asked for, or asks first. One that would not be read back
    /// as written is dropped.
    ///
    /// - Parameter isInSettings: Whether it was asked for in the settings window's Machines
    ///   pane, where the question then is, and not in Zutto's own window.
    mutating func changeMachines(_ edit: RemotesEdit, isInSettings: Bool) -> [WorkspacesEffect] {
        guard edit.isValid else {
            return []
        }

        if let question = question(before: edit, isInSettings: isInSettings) {
            remotes.question = question

            return []
        }

        return remotesReduce(remotes: &remotes, action: .changed(edit)).effects.map(WorkspacesEffect.remotes)
    }

    private func question(before edit: RemotesEdit, isInSettings: Bool) -> RemotesQuestion? {
        guard let machine = edit.machine.flatMap(remotes.machine(named:)) else {
            return nil
        }

        var asks = edit.endsConnection && losesSessions(machine)

        if case .remove = edit {
            asks = true
        }

        return asks ? RemotesQuestion(edit: edit, machine: machine, endsAtLogout: header(of: machine).endsAtLogout, isInSettings: isInSettings) : nil
    }

    /// Whether the sessions of a machine may end with Zutto's connection to it, also while
    /// that is made anew or was lost.
    private func losesSessions(_ machine: RemoteMachine) -> Bool {
        machine.isEnabled && header(of: machine).endsAtLogout == true
    }

    /// Takes the question back once it is not true any more: its machine went or is
    /// another, or would lose its sessions, which the question does not say.
    mutating func withdrawOutdatedRemotesQuestion() {
        guard let question = remotes.question else {
            return
        }

        if remotes.machine(named: question.machine.id) != question.machine || (losesSessions(question.machine) && question.endsAtLogout != true) {
            remotes.question = nil
        }
    }

    /// The question in Zutto's own window. It waits for what else the window asks, behind
    /// which it would be lost.
    var ownRemotesQuestion: RemotesQuestion? {
        guard let question = remotes.question, !question.isInSettings,
              closing.confirmation == nil, clipboardSheet == nil, claudeImportSheet == nil, newFolderPrompt == nil,
              !recentDirectories.isChoosing else {
            return nil
        }

        return question
    }

    /// The question in the settings window.
    var settingsRemotesQuestion: RemotesQuestion? {
        remotes.question.flatMap { $0.isInSettings ? $0 : nil }
    }
}
