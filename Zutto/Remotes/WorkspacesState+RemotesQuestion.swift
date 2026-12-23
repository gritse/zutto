//
//  WorkspacesState+RemotesQuestion.swift
//  Zutto
//

// Asking before a change of the list of machines that takes something away. Whether a
// machine's sessions outlive Zutto's connection is known of one that is connected.

nonisolated extension WorkspacesState {
    /// Makes a change the person asked for in the window in front, or asks first.
    mutating func changeMachines(_ edit: RemotesEdit) -> [WorkspacesEffect] {
        if let question = question(before: edit) {
            remotes.question = question

            return []
        }

        return remotesReduce(remotes: &remotes, action: .changed(edit)).effects.map(WorkspacesEffect.remotes)
    }

    private func question(before edit: RemotesEdit) -> RemotesQuestion? {
        guard let machine = edit.machine.flatMap(remotes.machine(named:)) else {
            return nil
        }

        var asks = edit.endsConnection && losesSessions(machine)

        if case .remove = edit {
            asks = true
        }

        return asks ? RemotesQuestion(edit: edit, machine: machine, endsAtLogout: header(of: machine).endsAtLogout, isInSettings: frontWindow == .settings) : nil
    }

    /// Whether the sessions of a machine may end with Zutto's connection to it.
    private func losesSessions(_ machine: RemoteMachine) -> Bool {
        let header = header(of: machine)

        return header.status == .ready && header.endsAtLogout
    }

    /// Takes the question back once it is not true any more: its machine went or is
    /// another, or would lose its sessions, which the question does not say.
    mutating func withdrawOutdatedRemotesQuestion() {
        guard let question = remotes.question else {
            return
        }

        if remotes.machine(named: question.machine.id) != question.machine || (losesSessions(question.machine) && !question.endsAtLogout) {
            remotes.question = nil
        }
    }

    /// The question in Zutto's own window. It waits for what else the window asks, behind
    /// which it would be lost.
    var ownRemotesQuestion: RemotesQuestion? {
        guard let question = remotes.question, !question.isInSettings,
              closing.confirmation == nil, clipboardSheet == nil, claudeImportSheet == nil, newFolderPrompt == nil else {
            return nil
        }

        return question
    }

    /// The question in the settings window.
    var settingsRemotesQuestion: RemotesQuestion? {
        remotes.question.flatMap { $0.isInSettings ? $0 : nil }
    }
}
