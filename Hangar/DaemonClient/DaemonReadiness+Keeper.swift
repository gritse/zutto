//
//  DaemonReadiness+Keeper.swift
//  Hangar
//

import Foundation
import HangarRelay

// When this agent's daemon does not answer, the daemon of the copy that keeps the
// catalog serves it, if it comes after this agent in `AgentOrder` (`DaemonRoute`
// decides): this agent's daemon never takes the catalog from it, and the window
// reaches the catalog through the agent's socket all the same.

extension DaemonReadiness {
    /// Who keeps the catalog, when another copy's daemon does.
    func keeper() async -> DaemonRoute.Answer {
        guard let hello = try? await agent.hello(), let build = hello.build, ProgramBuild.isBuild(build), build != place?.agent.text else {
            return .none
        }

        return .anotherKeeper(build: build, order: hello.order)
    }

    /// This agent's place in `AgentOrder`: its number, and when its copy was
    /// installed, or now when it is not yet, as it would be the newest then. `nil`
    /// without a number.
    var ownOrder: AgentOrder? {
        guard let agentNumber, let place else {
            return nil
        }

        let now = Int(Date.now.timeIntervalSince1970 * 1_000_000)

        return AgentOrder(number: agentNumber, installed: AgentOrder.installed(place.folder) ?? now)
    }
}
