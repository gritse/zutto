//
//  WorkspacesState+Presence.swift
//  Zutto
//

import ZuttoRelay

// Whether somebody is at this Mac, as every agent that answers is told it, this Mac's and
// those of the machines in the list: they see here what a phone would be told, so an agent
// tells phones nothing meanwhile (`presence`, "What a phone is told" in `architecture.md`).
// It is told for a while, again and again while it stands, at once to an agent that
// connects, and once more when they left or closed the lid. An app that quits or is killed says nothing: what
// it said last runs out.

nonisolated extension WorkspacesState {
    /// Whether an agent answers, which can be told who is here.
    var isThereAnAgentToTell: Bool {
        catalog.machines.values.contains { $0.phase == .ready }
    }

    /// Has this Mac looked at from the first agent that answers to the last that does.
    ///
    /// - Parameter wasThereOne: Whether there was one before the action.
    mutating func followAgentsToTell(wasThereOne: Bool) -> [WorkspacesEffect] {
        guard isThereAnAgentToTell != wasThereOne else {
            return []
        }

        guard !wasThereOne else {
            isSomebodyThere = nil

            return [.presence(.rest)]
        }

        return [.presence(.watch)]
    }

    /// Takes what a look at this Mac came to, and tells it to every agent that answers.
    mutating func takePresence(_ isSomebodyThere: Bool?) -> [WorkspacesEffect] {
        self.isSomebodyThere = isSomebodyThere

        guard let isSomebodyThere else {
            return []
        }

        return catalog.machines
            .filter { $0.value.phase == .ready }
            .keys
            .sorted { ($0.remoteName ?? "") < ($1.remoteName ?? "") }
            .map { .catalog(.send($0, MachineCatalog.presence(isSomebodyThere: isSomebodyThere, zutto: ThisZutto.id))) }
    }

    /// Tells an agent that answers from now on that somebody is here. That nobody is, it need
    /// not hear: whatever this Zutto told it before runs out by itself.
    func tellPresence(to machine: CatalogMachine) -> [WorkspacesEffect] {
        guard isSomebodyThere == true else {
            return []
        }

        return [.catalog(.send(machine, MachineCatalog.presence(isSomebodyThere: true, zutto: ThisZutto.id)))]
    }
}

nonisolated extension MachineCatalog {
    /// For how long an agent believes that somebody is here, in seconds: over two looks
    /// (`PresenceLooks.step`), so that one that comes late costs nothing.
    static let presenceSeconds = 150

    static func presence(isSomebodyThere: Bool, zutto: String) -> CatalogRequest {
        .presence(id: CatalogOwnID.presence, CatalogPresence(zutto: zutto, seconds: isSomebodyThere ? presenceSeconds : 0))
    }
}
