//
//  AgentChannel.swift
//  Hangar
//

import HangarRelay

/// The connection to the Hangar Agent that keeps this Mac's catalog, on the agent's
/// socket of this build kind (`AgentSocket`), whichever copy's daemon listens there.
///
/// It says `hello` as soon as it is connected, as the agent wants it within a few
/// seconds, and waits for the answer a while at most. What comes after it is read in
/// a task of its own, line by line (`DaemonLineReader`, up to the long length a
/// connection that said `hello` with a version may have), and handed on as it comes.
/// A line that cannot be read is skipped; one that is too long ends the connection,
/// as the lines after it cannot be told apart.
///
/// The socket is connected to on the main actor, as every socket the app connects to
/// is (`SessionSocket.connect`).
final class AgentChannel: AgentConnecting {
    /// The agent's socket.
    let path: String

    /// How long the agent has to answer `hello`.
    private let helloLimit: Duration

    private var transport: DescriptorTransport?

    init(path: String, helloLimit: Duration = .seconds(5)) {
        self.path = path
        self.helloLimit = helloLimit
    }

    func connect() async throws(DaemonAskError) -> AsyncStream<AgentLine> {
        disconnect()

        let descriptor: Int32

        do throws(SessionSocketError) {
            descriptor = try SessionSocket.connect(to: path)
        } catch {
            throw .notReached(reason: error.message)
        }

        guard let transport = DescriptorTransport(socket: descriptor, log: .ofTheDaemon) else {
            throw .notReached(reason: "no descriptor is left for the connection")
        }

        transport.send(DaemonLine.encoded(CatalogRequest.hello()))

        var reader = DaemonLineReader(transport.received, maxLength: DaemonLineReader.longLength)

        do throws(DaemonAskError) {
            try await greet(&reader, on: transport)
        } catch {
            transport.close()

            throw error
        }

        self.transport = transport

        let (lines, continuation) = AsyncStream.makeStream(of: AgentLine.self)

        Task { [reader] in
            var reader = reader

            while case .line(let line) = await reader.next() {
                if let read = AgentLine(line) {
                    continuation.yield(read)
                }
            }

            transport.close()
            continuation.finish()
        }

        return lines
    }

    /// Reads the answer to `hello`, a while at most, and checks it.
    private func greet(_ reader: inout DaemonLineReader, on transport: DescriptorTransport) async throws(DaemonAskError) {
        let limit = Task { [helloLimit] in
            guard (try? await Task.sleep(for: helloLimit)) != nil else {
                return
            }

            transport.close()
        }

        let first = await reader.next()

        limit.cancel()

        guard case .line(let line) = first else {
            throw .noAnswer
        }

        guard let hello = DaemonLine.decoded(CatalogReply.self, from: line) else {
            throw .unreadable
        }

        if let status = hello.status, status != SessionExitStatus.done {
            throw .refused(status: status, message: hello.message ?? "")
        }

        guard let version = hello.catalog, CatalogVersion.current.spoken(with: version) != nil else {
            throw .refused(status: SessionExitStatus.usage, message: "the agent speaks no version of the catalog's protocol this app speaks")
        }
    }

    func send(_ request: CatalogRequest) {
        transport?.send(DaemonLine.encoded(request))
    }

    func disconnect() {
        transport?.close()
        transport = nil
    }
}
