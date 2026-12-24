//
//  FakeAgentChannel.swift
//  Zutto
//

import ZuttoProtocol

/// A connection to an agent that a test plays. With a catalog it answers as an agent
/// does: a snapshot and a reply to `subscribe`, and to a change the events
/// `Catalog.apply` gives, told to every channel on the same agent that subscribed
/// (`joined()`), then the reply. Without one it answers nothing by itself, and the
/// test says what comes (`tell`, `reply`, `end`).
public final class FakeAgentChannel: AgentConnecting {
    /// What the channels made on one agent share: its catalog, and who subscribed.
    private final class Agent {
        var catalog: Catalog?
        var subscribers: [FakeAgentChannel] = []

        init(catalog: Catalog?) {
            self.catalog = catalog
        }
    }

    /// How each connection goes, in order, the last one again and again: `nil` for one
    /// that is taken, or what fails it.
    var connections: [CatalogTrouble?]

    /// Whether a change is answered, or left without a reply, as by an agent that
    /// stopped answering.
    var answersChanges = true

    /// Whether a `ping` is answered, or left without a reply, as on a connection
    /// whose network went.
    var answersPings = true

    /// Whether a connection waits to be made until the test says (`letConnect`).
    var waitsToConnect = false

    /// What the agent says of itself in its answer to `hello`.
    var greeting = AgentGreeting()

    private var connectWaiters: [CheckedContinuation<Void, Never>] = []

    /// How often a connection was asked for.
    private(set) var connects = 0

    /// Every request sent on an open connection, in order.
    private(set) var sent: [CatalogRequest] = []

    private let agent: Agent
    private var continuation: AsyncStream<AgentLine>.Continuation?

    public init(connections: [CatalogTrouble?] = [nil], catalog: Catalog? = nil) {
        self.connections = connections
        agent = Agent(catalog: catalog)
    }

    private init(on agent: Agent) {
        connections = [nil]
        self.agent = agent
    }

    /// The catalog the agent keeps and answers from, or `nil` for one that answers
    /// nothing by itself.
    var catalog: Catalog? {
        get { agent.catalog }
        set { agent.catalog = newValue }
    }

    /// Another Zutto's connection to the same agent.
    func joined() -> FakeAgentChannel {
        FakeAgentChannel(on: agent)
    }

    /// Whether a connection is open.
    var isConnected: Bool {
        continuation != nil
    }

    public func connect() async throws(CatalogTrouble) -> ConnectedAgent {
        disconnect()
        connects += 1

        if waitsToConnect {
            await withCheckedContinuation { connectWaiters.append($0) }
        }

        let next = connections.first ?? nil

        if connections.count > 1 {
            connections.removeFirst()
        }

        if let next {
            throw next
        }

        let (lines, continuation) = AsyncStream.makeStream(of: AgentLine.self)

        self.continuation = continuation

        return ConnectedAgent(greeting: greeting, lines: lines)
    }

    public func send(_ request: CatalogRequest) {
        guard continuation != nil else {
            return
        }

        sent.append(request)
        answer(request)
    }

    public func disconnect() {
        end()
    }

    /// Lets the connections that wait be made.
    func letConnect() {
        let waiting = connectWaiters

        connectWaiters = []
        waiting.forEach { $0.resume() }
    }

    /// Tells an event on the open connection.
    func tell(_ event: CatalogEvent) {
        continuation?.yield(.event(event))
    }

    /// Answers on the open connection.
    func reply(_ reply: CatalogReply) {
        continuation?.yield(.reply(reply))
    }

    /// Ends the open connection, as the agent does when it hands the catalog over or
    /// ends, saying why first, as a channel through `ssh` does.
    func end(_ trouble: CatalogTrouble) {
        continuation?.yield(.ended(trouble))
        end()
    }

    /// Ends the open connection, as the agent does when it hands the catalog over or
    /// ends.
    func end() {
        continuation?.finish()
        continuation = nil
        agent.subscribers.removeAll { $0 === self }
    }

    private func answer(_ request: CatalogRequest) {
        if request.ask == CatalogRequest.pingWord {
            if answersPings {
                reply(.done(id: request.id, revision: agent.catalog?.revision ?? 0))
            }

            return
        }

        guard var catalog = agent.catalog else {
            return
        }

        if request.ask == CatalogRequest.subscribeWord {
            if !agent.subscribers.contains(where: { $0 === self }) {
                agent.subscribers.append(self)
            }

            tell(.snapshot(catalog))
            reply(.done(id: request.id, revision: catalog.revision))

            return
        }

        guard answersChanges else {
            return
        }

        let applied = catalog.apply(request, socketFolder: "/tmp")

        agent.catalog = catalog

        for subscriber in agent.subscribers {
            applied.events.forEach(subscriber.tell)
        }

        reply(applied.reply)
    }
}
