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

    /// Connects, and says when the way to the machine is there, before its agent
    /// answers: an agent that hangs is then told from a machine that is not reached. A
    /// channel that cannot tell says nothing.
    ///
    /// - Parameter onReached: Called once the machine was reached, with whether it is
    ///   over the connection from before, so that all that rode it still does.
    func connect(onReached: (_ isSameConnection: Bool) -> Void) async throws(CatalogTrouble) -> ConnectedAgent

    /// Sends a request on the open connection. Without one it goes nowhere: whoever
    /// sends it asks again on the next.
    func send(_ request: CatalogRequest)

    /// Ends the open connection, if there is one.
    func disconnect()

    /// Ends the open connection because a request or a `ping` went unanswered on it:
    /// what it rode may be gone.
    func giveUp()

    /// Ends the open connection, or the try to make one, because this Mac slept and
    /// nothing came over it any more: what it rode is dead, and is made anew.
    func giveUpAsDead()

    /// When anything arrived last over what the connection rides, also for others that
    /// ride it, or `nil` from a channel that cannot tell. An answer that waits behind a
    /// terminal's output on a slow line is late, and its agent is still there.
    var heard: ContinuousClock.Instant? { get }
}

extension AgentConnecting {
    public var heard: ContinuousClock.Instant? {
        nil
    }

    public func connect(onReached: (_ isSameConnection: Bool) -> Void) async throws(CatalogTrouble) -> ConnectedAgent {
        try await connect()
    }

    public func giveUp() {
        disconnect()
    }

    public func giveUpAsDead() {
        giveUp()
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
