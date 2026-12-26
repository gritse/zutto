//
//  MobileState+Settling.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoProtocol

// How what was asked of a machine's agent is settled. The shared library's part of
// the state lays what was asked over the catalog, asks it again after a
// reconnection, and takes it off when the agent answers or when it is given up.
// The engine reads from that part what became of each request of the person's:
//
// - Answered: the request is among the pending ones before the agent's reply is
//   taken and gone after it. One the agent refused failed, with the agent's words.
// - Given up: a request the engine still awaits is not pending any more and no
//   reply took it, as after about two minutes of tries, or when the app was left.
//   No answer comes for these, so nothing is said until the machine told its list
//   again. Then they are held against it: what was made after all is no failure,
//   and only the rest is (`.noAnswer`).
//
// The requests of one thing the person did fail as one change, with the first
// reason there was, once none of them is awaited any more.

nonisolated extension MobileState {
    /// The request that a word of a machine's agent answers, before the shared
    /// library's reducer takes it: its number, and whether the agent made it.
    /// `nil` for anything but a reply to a request that is pending.
    func requestAnswered(by action: CatalogAction) -> (id: Int, isDone: Bool)? {
        guard case .replied(let machine, let reply) = action, let id = reply.id, catalog?.machines[machine]?.pending[id] != nil else {
            return nil
        }

        return (id, reply.status == SessionExitStatus.done)
    }

    /// The shared library's reducer took an agent's reply: the request it answers
    /// is awaited no more, and one that was refused has the agent's words, which
    /// the library keeps of the last change it refused.
    mutating func settle(_ answered: (id: Int, isDone: Bool), on machine: CatalogMachine) {
        guard let id = Machine.ID(machine), let known = catalog?.machines[machine], known.pending[answered.id] == nil else {
            return
        }

        changes.answered(answered.id, by: id, refusing: answered.isDone ? nil : known.refusal ?? "")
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

            // Its agent answered `subscribe` and no snapshot is awaited: what the
            // machine told is its list as it is now.
            let isListKnown = known.phase == .ready && known.subscription == nil
            var awaited: [AskedChange] = []
            var left: [String] = []

            for var change in changes.asked[machine] ?? [] {
                for id in change.open.keys.sorted() where known.pending[id] == nil {
                    if let request = change.open.removeValue(forKey: id) {
                        change.givenUp.append(request)
                    }
                }

                if isListKnown, !change.givenUp.isEmpty {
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
                    changes.fail(FailedChange(machine: machine, what: change.what, label: change.label, why: why))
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
