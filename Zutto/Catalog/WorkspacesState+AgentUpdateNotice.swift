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

    /// The alert as the window shows it: held back while a machine in the list that is
    /// switched on is still in its first connection, as it may be refused too.
    var agentUpdateNoticeToShow: AgentUpdateNotice? {
        guard let agentUpdateNotice else {
            return nil
        }

        let waiting = remotes.machines.contains { machine in
            guard machine.isEnabled else {
                return false
            }

            let phase = catalog.machines[.machine(machine.id)]?.phase

            return phase == nil || phase == .connecting
        }

        return waiting ? nil : agentUpdateNotice
    }

    /// The person put the alert away: it is not shown again in this run.
    mutating func dismissAgentUpdateNotice() {
        agentUpdateNotice = nil
        agentUpdateNoticeWasShown = true
    }
}
