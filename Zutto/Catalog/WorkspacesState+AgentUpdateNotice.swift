//
//  WorkspacesState+AgentUpdateNotice.swift
//  Zutto
//

// The alert that a machine in the list needs this version of Zutto: once in a run,
// set by the first refusal of a machine's agent as older than this Zutto, and joined by
// the next while it is open. This Mac's agent is never in it: its own app's update
// brings it.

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

    /// The person put the alert away: it is not shown again in this run.
    mutating func dismissAgentUpdateNotice() {
        agentUpdateNotice = nil
        agentUpdateNoticeWasShown = true
    }
}

nonisolated extension CatalogTrouble {
    /// Whether it says that the machine's agent is older than this Zutto, which an
    /// update there mends.
    var asksForAnUpdateThere: Bool {
        switch self {
        case .olderVersion, .tooOld: true
        default: false
        }
    }
}
