//
//  WorkspacesState+AgentUpdateNotice.swift
//  Zutto
//

// The alert that a machine in the list needs this version of Zutto: once in a run,
// noted at each refusal of a machine's agent as older than this Zutto, and shown once
// every machine in the list that is switched on had its first answer, so that the one
// alert names all of them; SwiftUI's alert does not change once it is up, so one
// refused after it showed is not named. This Mac's agent is never in it: its own app's
// update brings it.

nonisolated extension WorkspacesState {
    /// Notes a machine whose agent a catalog's action says is older than this Zutto.
    mutating func noteAgentUpdate(after action: CatalogAction) {
        guard case .unreachable(.machine(let name), let trouble) = action, trouble.asksForAnUpdateThere else {
            return
        }

        guard !agentUpdateNoticeWasShown, let machine = remotes.machines.first(where: { $0.id == name }) else {
            return
        }

        var notice = agentUpdateNotice ?? AgentUpdateNotice()

        notice.add(AgentUpdateNotice.Machine(name: machine.name, kind: machine.kind))
        agentUpdateNotice = notice
    }

    /// The alert as the window shows it: once it is due, until it is put away.
    var agentUpdateNoticeToShow: AgentUpdateNotice? {
        sheetToShow == .agentUpdate ? agentUpdateNotice : nil
    }

    /// Makes the alert due, for good, once no machine in the list that is switched on
    /// is still in its first connection, as it may be refused too. Called after every
    /// action: a machine connecting again later, as after Reconnect, does not take an
    /// alert that is up away.
    mutating func followAgentUpdateNotice() {
        guard agentUpdateNotice != nil, !agentUpdateNoticeIsDue else {
            return
        }

        let waiting = remotes.machines.contains { machine in
            guard machine.isEnabled else {
                return false
            }

            let phase = catalog.machines[.machine(machine.id)]?.phase

            return phase == nil || phase == .connecting
        }

        agentUpdateNoticeIsDue = !waiting
    }

    /// The person put the alert away: it is not shown again in this run.
    mutating func dismissAgentUpdateNotice() {
        agentUpdateNotice = nil
        agentUpdateNoticeIsDue = false
        agentUpdateNoticeWasShown = true
    }
}
