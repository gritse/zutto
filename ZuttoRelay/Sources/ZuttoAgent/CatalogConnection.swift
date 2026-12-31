//
//  CatalogConnection.swift
//  Zutto Agent
//

import ZuttoRelay

/// One connection to the agent's socket, for as long as it lasts: many lines each
/// way (`DaemonLineReader`).
///
/// The first line is `hello` with the versions the asker speaks, sent within a
/// while, and answered with the agent's own (`CatalogVersion`). What else comes
/// first, or versions with none in common, is answered and the connection closed,
/// but for the hand-over's `hello`, after which only `retire` and `ping` are taken.
/// After the hello a line may have up to `DaemonLineReader.longLength` bytes; a
/// longer one closes the connection, and so does sending much more than is
/// answered. Its requests are answered in order, each before the next is read, but for
/// `push_test`, which waits for a server and is answered when that is through: who asks
/// takes a connection on which its `ping` is not answered meanwhile for a dead one. A
/// line that is no request is refused, and the connection goes on. A newer agent
/// asks on it to take the catalog over (`retire`, `DaemonCatalog+Retiring.swift`). Events are sent
/// on it between the replies once it subscribed (`CatalogKeeper`).
@MainActor
final class CatalogConnection: CatalogSubscriber {
    let transport: any WireTransport
    let keeper: CatalogKeeper
    let hello: CatalogReply

    /// What hands the catalog over when a newer agent asks with `retire`, and says
    /// what to answer, or `nil` where nothing does: `retire` is refused then.
    var retire: (@MainActor (CatalogRequest) async -> CatalogReply)?

    /// What is called once the answer that the catalog was handed over was sent.
    var whenRetired: (@MainActor () -> Void)?

    /// What says whether the agent's sessions end at logout, which `hello` is
    /// answered with, or `nil` where nothing does (`LogoutLook`).
    var logout: LogoutLook?

    /// Whether the asker said the hand-over's `hello` and speaks no version of the
    /// protocol in common with this agent: only `retire` and `ping` are taken from
    /// it, and anything else is refused (`CatalogConnection+Greeting.swift`).
    var handsOverOnly = false

    /// The message a phone asked for and waits to hear of (`push_test`), while it is on its
    /// way.
    private var testing: Task<Void, Never>?

    /// - Parameter hello: What `hello` is answered with, but the request's `id`.
    init(_ transport: any WireTransport, keeper: CatalogKeeper, hello: CatalogReply) {
        self.transport = transport
        self.keeper = keeper
        self.hello = hello
    }

    /// Sends an event. A peer that stops reading for long loses the connection
    /// (the transport's send limit).
    func tell(_ event: CatalogEvent) {
        transport.send(DaemonLine.encoded(event))
    }

    /// Returns once what was sent left, or the connection is lost.
    func drained() async {
        await transport.drained()
    }

    /// Ends the connection from this end, after what was sent.
    func close() {
        transport.close()
    }

    /// Serves the connection until it ends.
    ///
    /// - Parameters:
    ///   - helloTime: How long the asker has to say `hello`.
    ///   - backlog: How many bytes the asker may send that were not read yet.
    func serve(helloTime: Duration, backlog: Int) async {
        keeper.desk.accepted(self)

        defer {
            testing?.cancel()
            keeper.unsubscribe(self)
            keeper.desk.hungUp(self)
            transport.close()
        }

        var reader = DaemonLineReader(transport.received, backlog: backlog) { [transport] in
            transport.close()
        }

        let timeLimit = Task { [transport] in
            guard (try? await Task.sleep(for: helloTime)) != nil else {
                return
            }

            transport.close()
        }

        let first = await reader.next()

        timeLimit.cancel()

        guard await greet(first) else {
            return
        }

        reader.maxLength = DaemonLineReader.longLength

        while true {
            switch await reader.next() {
            case .line(let line):
                guard await answer(line) else {
                    return
                }

            case .tooLong:
                send(.refused(id: nil, "a request has at most \(DaemonLineReader.longLength) bytes"))

                return

            case .ended, .nothingInTime:
                return
            }
        }
    }

    /// Answers a line after the hello, and says whether the connection goes on:
    /// not once the catalog was handed over on it.
    private func answer(_ line: [UInt8]) async -> Bool {
        guard let request = DaemonLine.decoded(CatalogRequest.self, from: line) else {
            send(.refused(id: nil))

            return true
        }

        // A second `hello` does not make such a connection one that speaks the
        // protocol.
        guard !handsOverOnly || request.ask == CatalogRequest.retireWord || request.ask == CatalogRequest.pingWord else {
            send(.refused(id: request.id, "a connection that said hello with version \(CatalogVersion.handover.version) asks only retire and ping"))

            return true
        }

        guard request.ask != CatalogRequest.helloWord else {
            send(await hello(to: request))

            return true
        }

        guard request.ask != CatalogRequest.pushTestWord else {
            test(request)

            return true
        }

        guard request.ask == CatalogRequest.retireWord, let retire else {
            send(await keeper.answer(request, from: self))

            return true
        }

        let reply = await retire(request)

        send(reply)

        guard reply.status == SessionExitStatus.done else {
            return true
        }

        await transport.drained()
        whenRetired?()

        return false
    }

    /// Has a message sent that a phone asked for, one at a time, and answers once it went,
    /// or did not, while the connection reads on. It ends with the connection.
    private func test(_ request: CatalogRequest) {
        guard testing == nil else {
            send(.notApplicable(id: request.id, "a message that was asked for is on its way already"))

            return
        }

        testing = Task { [weak self, keeper] in
            guard let self else {
                return
            }

            let reply = await keeper.answer(request, from: self)

            testing = nil

            if !Task.isCancelled {
                send(reply)
            }
        }
    }

    func send(_ reply: CatalogReply) {
        transport.send(DaemonLine.encoded(reply))
    }
}
