//
//  AgentReducer.swift
//  Hangar
//

/// Applies what happened to the window's knowledge of who starts the sessions on this
/// Mac, and returns what is to be done about it.
nonisolated func agentReduce(standing: inout AgentStanding, action: AgentAction) -> [AgentEffect] {
    switch action {
    case .standingChanged(let found):
        standing = found

        return []

    case .settingsRequested:
        return [.openSettings]
    }
}
