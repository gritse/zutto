//
//  AgentAsking.swift
//  Hangar
//

import HangarRelay

/// Asks the agent that keeps the catalog, on the agent's socket of this build kind
/// (`AgentSocket`), who it is: any copy's daemon may keep it. The live one connects
/// for the question (`AgentConnection`); a test hands in one that answers what it is
/// told to (`FakeAgent`).
protocol AgentAsking: AnyObject {
    /// The keeper's build and order (`AgentOrder`). One whose versions have none in
    /// common with the app's is refused.
    func hello() async throws(DaemonAskError) -> DaemonHello
}
