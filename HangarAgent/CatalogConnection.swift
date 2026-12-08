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
/// After the hello a line may have up to `DaemonLineReader.longLength` bytes, and
/// each request is answered before the next is read: one request at a time. A
/// line that is no request is refused, and the connection goes on. Events are sent
/// on it between the replies once it subscribed (`CatalogKeeper`).
@MainActor
final class CatalogConnection {
    private let transport: DescriptorTransport
    private let keeper: CatalogKeeper
    private let hello: CatalogReply

    /// Takes a connection that was accepted, or closes it when it cannot be used.
    init?(_ descriptor: Int32, keeper: CatalogKeeper, hello: CatalogReply, log: SessionLog) {
        guard let transport = DescriptorTransport(socket: descriptor, log: log) else {
            return nil
        }

        self.transport = transport
        self.keeper = keeper
        self.hello = hello
    }

    /// Sends an event. A peer that stops reading for long loses the connection
    /// (`DescriptorTransport.usualSendLimit`).
    func tell(_ event: CatalogEvent) {
        transport.send(DaemonLine.encoded(event))
    }

    /// Ends the connection from this end, after what was sent.
    func close() {
        transport.close()
    }

    /// Serves the connection until it ends.
    ///
    /// - Parameter helloTime: How long the asker has to say `hello`.
    func serve(helloTime: Duration) async {
        defer {
            keeper.unsubscribe(self)
            transport.close()
        }

        var reader = DaemonLineReader(transport.received)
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
                answer(line)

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

        guard let request, request.ask == CatalogRequest.helloWord, let version = request.version else {
            send(.refused(id: request?.id, "the first line on this socket is hello with a version"))

            return false
        }

        let theirs = CatalogVersion(version: version, minVersion: request.minVersion ?? version)

        guard CatalogVersion.current.spoken(with: theirs) != nil else {
            var reply = hello

            reply.status = SessionExitStatus.usage
            reply.message = "no version of the protocol in common"
            send(reply)

            return false
        }

        send(hello)

        return true
    }

    /// Answers a line after the hello.
    private func answer(_ line: [UInt8]) {
        guard let request = DaemonLine.decoded(CatalogRequest.self, from: line) else {
            send(.refused(id: nil))

            return
        }

        send(request.ask == CatalogRequest.helloWord ? hello : keeper.answer(request, from: self))
    }

    private func send(_ reply: CatalogReply) {
        transport.send(DaemonLine.encoded(reply))
    }
}
