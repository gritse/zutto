//
//  AgentConnecting.swift
//  Zutto
//

import ZuttoProtocol

/// A long-lived connection to the Zutto Agent that keeps a machine's catalog, one at a
/// time: it is made, says `hello` at once, and then carries requests one way and
/// events and replies the other, until either side ends it. The live ones are
/// `AgentChannel`, on this Mac's agent socket, and `RemoteAgentChannel`, through
/// `ssh` to another machine's agent; a test hands in `FakeAgentChannel`.
public protocol AgentConnecting: AnyObject {
    /// Connects, says `hello` and checks the answer: the agent must speak a version
    /// of the catalog's protocol the app speaks. Returns what the agent said of
    /// itself, and what it sends from then on, which ends with the connection, and,
    /// from a channel that can tell, with why it ended (`AgentLine.ended`). A
    /// connection that was open is closed first.
    ///
    /// - Throws: Why the agent could not be reached.
    func connect() async throws(CatalogTrouble) -> ConnectedAgent

    /// Sends a request on the open connection. Without one it goes nowhere: whoever
    /// sends it asks again on the next.
    func send(_ request: CatalogRequest)

    /// Ends the open connection, if there is one.
    func disconnect()

    /// Ends the open connection because a request or a `ping` went unanswered on it:
    /// what it rode may be gone.
    func giveUp()

    /// When anything arrived last over what the connection rides, also for others that
    /// ride it, or `nil` from a channel that cannot tell. An answer that waits behind a
    /// terminal's output on a slow line is late, and its agent is still there.
    var heard: ContinuousClock.Instant? { get }
}

extension AgentConnecting {
    public var heard: ContinuousClock.Instant? {
        nil
    }

    public func giveUp() {
        disconnect()
    }
}

/// A connection to an agent that answered `hello`: what it said of itself, and the
/// lines it sends after that.
public nonisolated struct ConnectedAgent: Sendable {
    let greeting: AgentGreeting
    let lines: AsyncStream<AgentLine>

    public init(greeting: AgentGreeting, lines: AsyncStream<AgentLine>) {
        self.greeting = greeting
        self.lines = lines
    }
}
