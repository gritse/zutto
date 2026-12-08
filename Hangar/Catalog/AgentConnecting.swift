//
//  AgentConnecting.swift
//  Hangar
//

import HangarRelay

/// A long-lived connection to the Hangar Agent that keeps a machine's catalog, one at a
/// time: it is made, says `hello` at once, and then carries requests one way and
/// events and replies the other, until either side ends it. The live one is
/// `AgentChannel`, on the agent's socket; a test hands in `FakeAgentChannel`.
protocol AgentConnecting: AnyObject {
    /// Connects, says `hello` and checks the answer: the agent must speak a version
    /// of the catalog's protocol the app speaks. Returns what the agent sends from
    /// then on, which ends with the connection. A connection that was open is closed
    /// first.
    func connect() async throws(DaemonAskError) -> AsyncStream<AgentLine>

    /// Sends a request on the open connection. Without one it goes nowhere: whoever
    /// sends it asks again on the next.
    func send(_ request: CatalogRequest)

    /// Ends the open connection, if there is one.
    func disconnect()
}
