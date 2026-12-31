//
//  WorkspacesState+Presence.swift
//  Zutto
//

import ZuttoRelay

// What every agent that answers is told of this Mac and of the person at it, this Mac's and those
// of the machines in the list (`client`): facts, by which each agent alone decides whether a
// phone is told ("Who is there" in `architecture.md`).
//
// | When | Who is told |
// |---|---|
// | An agent answers | It, after a fresh look |
// | Another window comes to the front, or this one; the screens go dark or light up | All, at once |
// | Other tabs can be read in the window | The agent of their machine, at most once a second |
// | A tab or the window is left, and the app heard something since the last word, or had when the last input was made | The agent, first with what was shown until then |
// | An input, a minute without a word (`PresenceLooks`) | All |
// | The Mac is about to sleep | All, that the app goes; and nothing more until somebody touches the Mac |
// | The app quits | All, that it goes, and it waits for their answers for half a second |
//
// With each word goes what the app had heard from that agent, by its marks: now, and when the last
// input was made. An app that is killed says nothing: its connections end.

nonisolated extension WorkspacesState {
    /// Whether an agent answers that can be told of this Mac: with none the Mac is not looked at.
    var isThereAnAgentToTell: Bool {
        catalog.machines.contains { $0.value.phase == .ready && !macFacts.refused.contains($0.key) }
    }

    /// The agents that are told, this Mac's first.
    private var agentsToTell: [CatalogMachine] {
        catalog.machines
            .filter { $0.value.phase == .ready && !macFacts.refused.contains($0.key) }
            .keys
            .sorted { ($0.remoteName ?? "") < ($1.remoteName ?? "") }
    }

    /// What the window shows, as the agent of a machine is told it. A machine that is listed twice
    /// is told the same on both connections, as the last of them speaks for the app.
    ///
    /// A tab can be read while its terminal is connected, whether the window is in front or not,
    /// but not in the Dock or under other windows.
    func shownToAgent(of machine: CatalogMachine) -> MacFacts.Shown {
        var shown = MacFacts.Shown(isInFront: isWindowActive, visible: [])

        guard !isWindowMinimized, !isWindowCovered, let workspace = selectedWorkspace, let own = catalogMachine(of: workspace),
              own == machine || catalog.machines[own]?.mirror?.id == catalog.machines[machine]?.mirror?.id
        else {
            return shown
        }

        shown.visible = workspace.shownTabs
            .filter { workspace.tabs[id: $0]?.relay?.phase == .attached }
            .compactMap(workspace.session(of:))
            .sorted()

        return shown
    }

    // MARK: After every action

    /// Has this Mac looked at from the first agent that answers to the last that does, and at once
    /// when something is there to tell; and asks what moment it is when an agent's mark came.
    ///
    /// - Parameter wasThereOne: Whether there was an agent to tell before the action.
    mutating func followMacFacts(wasThereOne: Bool) -> [WorkspacesEffect] {
        forgetFactsOfWhoIsGone()

        var effects: [WorkspacesEffect] = catalog.machines.contains { $0.value.mark != nil && $0.value.mark != macFacts.marks[$0.key]?.last }
            ? [.presence(.timeMarks)]
            : []

        if isThereAnAgentToTell != wasThereOne {
            macFacts.isWatched = !wasThereOne
            macFacts.isLookAsked = !wasThereOne

            return effects + [.presence(wasThereOne ? .rest : .watch)]
        }

        if macFacts.isWatched, !macFacts.isUntouched, macFacts.saysGoodbyeTo.isEmpty,
           !macFacts.isLookAsked || macFacts.isLookAskedForLater,
           agentsToTell.contains(where: { macFacts.isLookAsked ? isSomethingLeft(at: $0) : macFacts.said[$0]?.shown != shownToAgent(of: $0) }) {
            macFacts.isLookAsked = true
            macFacts.isLookAskedForLater = false
            effects.append(.presence(.look(after: .zero)))
        }

        return effects
    }

    /// Whether something was left that an agent was told is shown, and it did not hear yet what was
    /// so until then. That waits for nothing: a moment later the last input is about something else.
    private func isSomethingLeft(at machine: CatalogMachine) -> Bool {
        macFacts.said[machine].map { !$0.isLeftBehind && $0.shown.isLeft(for: shownToAgent(of: machine)) } ?? false
    }

    /// What was said on a connection that ended says nothing on the next; the marks stay with the
    /// machine, as what was heard was.
    private mutating func forgetFactsOfWhoIsGone() {
        let isReady = { [catalog] (machine: CatalogMachine) in catalog.machines[machine]?.phase == .ready }

        if !macFacts.said.keys.allSatisfy(isReady) {
            macFacts.said = macFacts.said.filter { isReady($0.key) }
        }

        if !macFacts.refused.allSatisfy(isReady) {
            macFacts.refused = macFacts.refused.filter(isReady)
        }

        if !macFacts.marks.keys.allSatisfy({ catalog.machines[$0] != nil }) {
            macFacts.marks = macFacts.marks.filter { catalog.machines[$0.key] != nil }
        }
    }

    // MARK: What a look came to

    mutating func takePresence(_ action: PresenceAction) -> [WorkspacesEffect] {
        switch action {
        case .looked(let look):
            macFacts.isLookAsked = false
            macFacts.isLookAskedForLater = false
            macFacts.isUntouched = look.lastInput == nil

            return tellAgents(of: look)

        case .fallingAsleep(let look):
            macFacts.isUntouched = true

            return tell(agentsToTell, of: look, away: CatalogClient.sleep)

        case .marksCame(let moment):
            for (machine, known) in catalog.machines {
                if let mark = known.mark {
                    macFacts.marks[machine, default: HeardMarks()].hear(mark, at: moment)
                }
            }

            return []

        // The goodbye, which `followGoodbye` follows.
        case .leaving, .goodbyeOver:
            return []
        }
    }

    /// Tells the agents for which it is time, or something changed.
    private mutating func tellAgents(of look: PresenceLook) -> [WorkspacesEffect] {
        guard look.lastInput != nil else {
            return []
        }

        var due: [CatalogMachine] = []
        var wait: Duration?
        let words = tellWhatWasLeft(look)

        for machine in agentsToTell {
            let shown = shownToAgent(of: machine)

            guard !look.isForAll, let said = macFacts.said[machine], said.areScreensDark == look.areScreensDark, said.shown.isInFront == shown.isInFront else {
                due.append(machine)

                continue
            }

            guard said.shown != shown else {
                // Whoever left it is back: the next time counts anew.
                macFacts.said[machine]?.isLeftBehind = false

                continue
            }

            let left = said.at + MacFacts.pause - look.at

            if left > .zero {
                wait = min(wait ?? left, left)
            } else {
                due.append(machine)
            }
        }

        let all = words + tell(due, of: look)

        guard let wait else {
            return all
        }

        macFacts.isLookAsked = true
        macFacts.isLookAskedForLater = true

        return all + [.presence(.look(after: wait))]
    }

    /// Who types into a tab that finished and goes on to the next one saw it: what is said once the
    /// other tab is shown would not say so, as each word says what is shown with it. So the facts
    /// as they were go first, but only where they say something of what the app heard that the
    /// agent does not know.
    private mutating func tellWhatWasLeft(_ look: PresenceLook) -> [WorkspacesEffect] {
        var words: [WorkspacesEffect] = []

        for machine in agentsToTell where isSomethingLeft(at: machine) {
            guard let said = macFacts.said[machine], let lastInput = look.lastInput else {
                continue
            }

            if said.heard != heard(from: machine, at: lastInput) {
                words += tell([machine], of: look, as: said.shown)
                // The word about what is shown now waits for nothing by this one.
                macFacts.said[machine]?.at = said.at
            }

            macFacts.said[machine]?.isLeftBehind = true
        }

        return words
    }

    private func heard(from machine: CatalogMachine, at lastInput: Duration) -> CatalogClient.Heard {
        CatalogClient.Heard(now: catalog.machines[machine]?.mark, input: macFacts.marks[machine]?.mark(at: lastInput))
    }

    private mutating func tell(
        _ machines: [CatalogMachine],
        of look: PresenceLook,
        as before: MacFacts.Shown? = nil,
        away: String? = nil,
        id: Int = CatalogOwnID.client
    ) -> [WorkspacesEffect] {
        guard let lastInput = look.lastInput else {
            return []
        }

        return machines.map { machine in
            let shown = before ?? shownToAgent(of: machine)
            let heard = heard(from: machine, at: lastInput)

            // No later input is about what was heard before this one.
            macFacts.marks[machine]?.forget(before: lastInput)
            macFacts.said[machine] = MacFacts.Said(at: look.at, areScreensDark: look.areScreensDark, shown: shown, heard: heard)

            let client = CatalogClient(
                look,
                lastInput: lastInput,
                shown: shown,
                heard: heard,
                app: ThisZutto.id,
                away: away
            )

            return .catalog(.send(machine, .client(id: id, client)))
        }
    }

    // MARK: The goodbye

    /// Puts a goodbye before the app's answer that it quits: every agent that answers is told that
    /// the app goes and when the last input was, and the app quits once each has said that it
    /// heard it, or after half a second (`PresenceHandler.goodbyeLimit`). Without it what the
    /// person saw finish just before they quit would be told to a phone. A machine of which
    /// nothing comes any more is not waited for.
    ///
    /// Only an answer says that it arrived: what was sent is written by a task, and by `ssh`,
    /// which are both ended as the app quits.
    mutating func sayGoodbyeBeforeQuitting(_ effects: [WorkspacesEffect]) -> [WorkspacesEffect] {
        guard effects.contains(.closing(.answerQuit(true))) else {
            return effects
        }

        let others = effects.filter { $0 != .closing(.answerQuit(true)) }

        // Asked again meanwhile: one answer is for both.
        guard macFacts.saysGoodbyeTo.isEmpty else {
            return others
        }

        macFacts.saysGoodbyeTo = Set(agentsToTell.filter { macFacts.isWatched && catalog.machines[$0]?.isSuspected == false })

        return macFacts.saysGoodbyeTo.isEmpty ? effects : others + [.presence(.leave)]
    }

    /// Follows the goodbye: says it once it is known when the last input was, and has the app
    /// quit once no agent is waited for.
    mutating func followGoodbye(after action: WorkspacesAction) -> [WorkspacesEffect] {
        guard !macFacts.saysGoodbyeTo.isEmpty else {
            return []
        }

        switch action {
        case .presence(.leaving(let look)):
            let words = tell(agentsToTell.filter(macFacts.saysGoodbyeTo.contains), of: look, away: CatalogClient.quit, id: CatalogOwnID.lastClient)

            guard words.isEmpty else {
                return words
            }

            // Nobody touched this Mac since it slept, and the agents know that the app went.
            macFacts.saysGoodbyeTo = []

        case .presence(.goodbyeOver):
            macFacts.saysGoodbyeTo = []

        case .catalog(.replied(let machine, let reply)) where reply.id == CatalogOwnID.lastClient:
            macFacts.saysGoodbyeTo.remove(machine)

        default:
            macFacts.saysGoodbyeTo = macFacts.saysGoodbyeTo.filter { catalog.machines[$0]?.phase == .ready }
        }

        return macFacts.saysGoodbyeTo.isEmpty ? [.closing(.answerQuit(true))] : []
    }

    // MARK: The answers

    /// An agent from before the word refuses it, and is not told again on this connection.
    mutating func takeAnswerToFacts(_ reply: CatalogReply, from machine: CatalogMachine) {
        if reply.id == CatalogOwnID.client, reply.status == SessionExitStatus.usage {
            macFacts.refused.insert(machine)
        }
    }
}
