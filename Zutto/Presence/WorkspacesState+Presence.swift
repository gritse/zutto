//
//  WorkspacesState+Presence.swift
//  Zutto
//

import ZuttoRelay

// Whether somebody is at this Mac, as every agent that answers is told it, this Mac's and
// those of the machines in the list: they see here what a phone would be told, so an agent
// tells phones nothing meanwhile (`presence`, "What a phone is told" in `architecture.md`).
// It is told for a while, again and again while it stands, at once to an agent that
// connects, and once more when they left or closed the lid; and with each word how long ago
// their last input was, as what finished after it they perhaps did not see. An app that quits
// or is killed says nothing: what it said last runs out.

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

    /// Takes what a look at this Mac came to, and tells it to every agent that answers. That
    /// nobody is here is told only after somebody was: else there is nothing to take back, and
    /// whatever was said before a sleep has run out.
    mutating func takePresence(_ isSomebodyThere: Bool?, sinceInput: Duration?) -> [WorkspacesEffect] {
        let wasSomebodyThere = self.isSomebodyThere == true

        self.isSomebodyThere = isSomebodyThere

        guard let isSomebodyThere, isSomebodyThere || wasSomebodyThere, let sinceInput,
              let presence = MachineCatalog.presence(isSomebodyThere: isSomebodyThere, sinceInput: sinceInput, zutto: ThisZutto.id)
        else {
            return []
        }

        return catalog.machines
            .filter { $0.value.phase == .ready }
            .keys
            .sorted { ($0.remoteName ?? "") < ($1.remoteName ?? "") }
            .map { .catalog(.send($0, presence)) }
    }

    /// Has this Mac looked at at once for an agent that answers from now on, while somebody is
    /// here: how long ago the last input was, as the look before found it, is too old to tell.
    func lookForNewAgent() -> [WorkspacesEffect] {
        isSomebodyThere == true ? [.presence(.watch)] : []
    }
}

nonisolated extension MachineCatalog {
    /// For how long an agent believes that somebody is here, in seconds: over two looks
    /// (`PresenceLooks.step`), so that one that comes late costs nothing.
    static let presenceSeconds = 150

    /// The most an agent takes for how long ago the last input was, in seconds.
    static let longestIdle = 600

    /// - Returns: `nil` when the last input was so long ago that no agent takes it: what was
    ///   said last has run out long before.
    static func presence(isSomebodyThere: Bool, sinceInput: Duration, zutto: String) -> CatalogRequest? {
        // A whole second more rather than less: what finished in it was perhaps not seen.
        let idle = Int((sinceInput / .seconds(1)).rounded(.up))

        guard idle <= longestIdle else {
            return nil
        }

        return .presence(id: CatalogOwnID.presence, CatalogPresence(zutto: zutto, seconds: isSomebodyThere ? presenceSeconds : 0, idle: max(idle, 0)))
    }
}
