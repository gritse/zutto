//
//  DaemonReadiness+Keeper.swift
//  Hangar
//

import Foundation
import os
import HangarRelay

// Until step 8 of 0.6, which removes it with the per-build socket's `start`: when this
// agent's daemon does not answer, the daemon of the copy that keeps the catalog may
// start the sessions, on its own per-build socket, if it comes after this agent in
// `AgentOrder` (`DaemonRoute` decides). This agent's daemon then never takes the
// catalog from it.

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

    /// Has sessions asked of the daemon that answered: this agent's, or another
    /// copy's that keeps the catalog, which is said loudly.
    func use(_ answer: DaemonRoute.Answer) {
        guard case .anotherKeeper(let build, let order) = answer, let place else {
            servingDaemon = daemon

            return
        }

        logger.warning("Sessions are started by another copy of Hangar Agent, \(build, privacy: .public) (\(order?.description ?? "no number", privacy: .public)), which keeps the catalog: this app's agent (\(self.ownOrder?.description ?? "no number", privacy: .public)) leaves it to it")

        servingDaemon = otherDaemon(DaemonSocket.path(of: place.build, agent: ProgramBuild(text: build), in: place.socketBase))
    }
}
