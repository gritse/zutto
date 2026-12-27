//
//  MobileState+Settling.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoProtocol

// How what was asked of a machine's agent is settled. The shared library's part of
// the state lays what was asked over the catalog, asks it again after a
// reconnection, and takes it off when the agent answers or when it is given up.
// The engine keeps each request of the person's that it awaits, and reads from that
// part what became of it:
//
// - Answered: the agent replied to a request that is awaited, and the library took
//   it off its pending ones. One the agent refused failed, with the agent's words,
//   or as gone when the agent had told by then that what it is about went, or the
//   place it was to go to. A new tab
//   that the agent made and whose session it could not start is a failed start: the
//   tab is in the list, ended.
// - Given up: a request that is awaited is not pending any more and no reply took
//   it, as after about two minutes of tries, or when the app was left. No answer
//   comes for these, so nothing is said until the machine told its catalog again.
//   Then they are held against it: what was made after all is no failure, and only
//   the rest is (`.noAnswer`).
//
// The requests of one thing the person did fail as one change, with the first
// reason there was, once none of them is awaited any more.

nonisolated extension MobileState {
    /// The shared library's reducer took a reply of a machine's agent: a request of
    /// the person's that it answers is awaited no more, and one the agent did not
    /// make says why.
    ///
    /// What the agent tells comes in the order it happened there, so when it
    /// refuses a request because another Zutto closed what it names a moment
    /// before, the event of that closing was told first: the catalog as the agent
    /// told it lacks the thing by now, and the change failed as one about what is
    /// gone, or whose place is, not with the agent's words for it, which name it by
    /// its id.
    mutating func settle(_ reply: CatalogReply, of machine: CatalogMachine) {
        guard let id = Machine.ID(machine), let number = reply.id, let known = catalog?.machines[machine] else {
            return
        }

        guard known.pending[number] == nil, let request = changes.awaited(number, of: id) else {
            return
        }

        guard reply.status != SessionExitStatus.done else {
            changes.answered(number, by: id, failing: nil)

            return
        }

        if let gone = known.whatIsGone(of: request) {
            changes.answered(number, by: id, failing: gone)

            return
        }

        // The agent's words, one line of them, and its status where none is left.
        let line = RemoteStatus.reason(in: known.refusal ?? "")
        let said = line.isEmpty ? MachineCatalog.words(refusingWith: reply.status) : line

        // An agent makes a new session in its catalog first and starts its holder
        // then: when that does not start, it keeps the session, ended, and answers
        // with why. The tab was made, and is in the list.
        var started: String?

        if request.ask == CatalogRequest.createWord, let session = request.session, known.mirror?.session(session) != nil {
            let tab = WorkspaceTab.ID(machine: id, session: session)

            started = list(of: id)?.tabs[tab]?.label
        }

        changes.answered(number, by: id, failing: .refused(said: said), startOf: started)
    }

    /// What holds after every action: a request that is awaited and not pending any
    /// more was given up; what was given up is judged once its machine's list is
    /// known again; and a change of which nothing is awaited any more is settled,
    /// which says it when it failed. What was asked of a machine that is not listed
    /// or not followed any more is dropped: its list is never known again.
    ///
    /// - Returns: The effects: a workspace that a failed change left without a tab
    ///   is asked to be closed again.
    mutating func settleChanges() -> [MobileEffect] {
        var effects: [MobileEffect] = []

        for machine in changes.asked.keys.sorted(by: { $0.rawValue < $1.rawValue }) {
            guard machines.record(machine) != nil, let known = catalog?.machines[machine.catalog] else {
                changes.asked[machine] = nil

                continue
            }

            var awaited: [AskedChange] = []
            var left: [String] = []

            for var change in changes.asked[machine] ?? [] {
                for id in change.open.keys.sorted() where known.pending[id] == nil {
                    if let request = change.open.removeValue(forKey: id) {
                        change.givenUp.append(request)
                    }
                }

                if known.isCatalogKnown, !change.givenUp.isEmpty {
                    if !known.isDone(change.givenUp), change.why == nil {
                        change.why = .noAnswer
                    }

                    change.givenUp = []
                }

                guard change.isSettled else {
                    awaited.append(change)

                    continue
                }

                if let why = change.why {
                    changes.fail(change.what, about: change.label, on: machine, why)
                    left += [change.madeWorkspace].compactMap { $0 }
                }
            }

            changes.asked[machine] = awaited.isEmpty ? nil : awaited

            // A new workspace whose tab was not made is closed again, unless a tab is
            // in it when the agent comes to it: another Zutto's, or its own after all.
            for workspace in left where known.view?.workspace(workspace) != nil {
                let requests = askAgent(of: machine) { [$0.askToClose(workspace: workspace, onlyIfEmpty: true)] } ?? []

                effects += requests.map { .catalog(.send(machine.catalog, $0)) }
            }
        }

        return effects
    }
}

nonisolated extension MachineCatalog {
    /// What the catalog, as the agent told it, lacks of what a request names as
    /// being there, or `nil` when it has it all: the thing the request is about
    /// (`.gone`: a session, a workspace or a folder that is named, moved or closed),
    /// or else the place that thing was to go to (`.placeGone`: the workspace of a
    /// session, the folder of a workspace, the folder a folder goes into). What a
    /// `create` makes is not named as being there.
    fileprivate func whatIsGone(of request: CatalogRequest) -> FailedChange.Why? {
        guard let mirror else {
            return nil
        }

        let makes = request.ask == CatalogRequest.createWord

        // A folder that is named, where an empty one is the top level.
        func lacks(_ folder: String?) -> Bool {
            folder.map { !$0.isEmpty && mirror.folder($0) == nil } ?? false
        }

        if let session = request.session {
            if !makes, mirror.session(session) == nil {
                return .gone
            }

            // The workspace its session goes into, or is in: where it is in is the
            // session's own, and gone with it.
            guard request.workspace.map({ mirror.workspace($0) == nil }) == true else {
                return nil
            }

            return makes || request.ask == CatalogRequest.moveWord ? .placeGone : .gone
        }

        if let workspace = request.workspace {
            if !makes, mirror.workspace(workspace) == nil {
                return .gone
            }

            // The folder a workspace goes into.
            return lacks(request.folder) ? .placeGone : nil
        }

        // A folder that is named, moved or closed, and the one it goes into.
        if !makes, lacks(request.folder) {
            return .gone
        }

        return lacks(request.parent) ? .placeGone : nil
    }
}
