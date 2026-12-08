//
//  CatalogConnection.swift
//  Hangar Agent
//

import HangarRelay

/// One connection to the agent's socket, for as long as it lasts: many lines each
/// way (`DaemonLineReader`).
///
/// The first line is `hello` with the versions the asker speaks, sent within a
/// while, and answered with the agent's own (`CatalogVersion`). What else comes
/// first, or versions with none in common, is answered and the connection closed.
/// After the hello a line may have up to `DaemonLineReader.longLength` bytes; a
/// longer one closes the connection, and so does sending much more than is
/// answered. Its requests are answered in order, each before the next is read. A
/// line that is no request is refused, and the connection goes on. A newer agent
/// asks on it to take the catalog over (`retire`, `DaemonCatalog+Retiring.swift`). Events are sent
/// on it between the replies once it subscribed (`CatalogKeeper`).
@MainActor
final class CatalogConnection: CatalogSubscriber {
    private let transport: any WireTransport
    private let keeper: CatalogKeeper
    private let hello: CatalogReply

    /// What hands the catalog over when a newer agent asks with `retire`, and says
    /// what to answer, or `nil` where nothing does: `retire` is refused then.
    var retire: (@MainActor (CatalogRequest) async -> CatalogReply)?

    /// What is called once the answer that the catalog was handed over was sent.
    var whenRetired: (@MainActor () -> Void)?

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
        defer {
            keeper.unsubscribe(self)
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

        guard greet(first) else {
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

    /// Answers the first line, and says whether the connection goes on.
    private func greet(_ first: DaemonLine.Read) -> Bool {
        guard case .line(let line) = first else {
            if first == .tooLong {
                send(.refused(id: nil, "a request has at most \(DaemonLine.maxLength) bytes"))
            }

            return false
        }

        let request = DaemonLine.decoded(CatalogRequest.self, from: line)

        // A hello without a version is an asker that speaks no catalog: it is
        // refused, and nothing is guessed for it.
        guard let request, request.ask == CatalogRequest.helloWord, let version = request.version else {
            send(.refused(id: request?.id, "the first line on this socket is hello with a version"))

            return false
        }

        let theirs = CatalogVersion(version: version, minVersion: request.minVersion ?? version)

        guard CatalogVersion.current.spoken(with: theirs) != nil else {
            var reply = hello(to: request)

            reply.status = SessionExitStatus.usage
            reply.message = "no version of the protocol in common"
            send(reply)

            return false
        }

        send(hello(to: request))

        return true
    }

    /// Answers a line after the hello, and says whether the connection goes on:
    /// not once the catalog was handed over on it.
    private func answer(_ line: [UInt8]) async -> Bool {
        guard let request = DaemonLine.decoded(CatalogRequest.self, from: line) else {
            send(.refused(id: nil))

            return true
        }

        guard request.ask != CatalogRequest.helloWord else {
            send(hello(to: request))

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

    /// The answer to a `hello`, with its `id`.
    private func hello(to request: CatalogRequest) -> CatalogReply {
        var reply = hello

        reply.id = request.id

        return reply
    }

    private func send(_ reply: CatalogReply) {
        transport.send(DaemonLine.encoded(reply))
    }
}
