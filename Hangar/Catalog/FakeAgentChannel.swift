//
//  FakeAgentChannel.swift
//  Hangar
//

import HangarRelay

/// A connection to an agent that a test plays. With a catalog it answers as an agent
/// does: a snapshot and a reply to `subscribe`, and to a change the events
/// `Catalog.apply` gives, then the reply. Without one it answers nothing by itself,
/// and the test says what comes (`tell`, `reply`, `end`).
final class FakeAgentChannel: AgentConnecting {
    /// How each connection goes, in order, the last one again and again: `nil` for one
    /// that is taken, or what fails it.
    var connections: [DaemonAskError?]

    /// The catalog the fake keeps and answers from, or `nil` for one that answers
    /// nothing by itself.
    var catalog: Catalog?

    /// How often a connection was asked for.
    private(set) var connects = 0

    /// Every request sent on an open connection, in order.
    private(set) var sent: [CatalogRequest] = []

    private var continuation: AsyncStream<AgentLine>.Continuation?

    init(connections: [DaemonAskError?] = [nil], catalog: Catalog? = nil) {
        self.connections = connections
        self.catalog = catalog
    }

    /// Whether a connection is open.
    var isConnected: Bool {
        continuation != nil
    }

    func connect() async throws(DaemonAskError) -> AsyncStream<AgentLine> {
        disconnect()
        connects += 1

        let next = connections.first ?? nil

        if connections.count > 1 {
            connections.removeFirst()
        }

        if let next {
            throw next
        }

        let (lines, continuation) = AsyncStream.makeStream(of: AgentLine.self)

        self.continuation = continuation

        return lines
    }

    func send(_ request: CatalogRequest) {
        guard continuation != nil else {
            return
        }

        sent.append(request)
        answer(request)
    }

    func disconnect() {
        end()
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
    /// ends.
    func end() {
        continuation?.finish()
        continuation = nil
    }

    private func answer(_ request: CatalogRequest) {
        guard var catalog else {
            return
        }

        if request.ask == CatalogRequest.subscribeWord {
            tell(.snapshot(catalog))
            reply(.done(id: request.id, revision: catalog.revision))

            return
        }

        let applied = catalog.apply(request, socketFolder: "/tmp")

        self.catalog = catalog
        applied.events.forEach(tell)
        reply(applied.reply)
    }
}
