//
//  AgentChannel.swift
//  Zutto
//

import ZuttoRelay

/// The connection to the Zutto Agent that keeps this Mac's catalog, on the agent's
/// socket of this build kind (`AgentSocket`), whichever copy's daemon listens there.
///
/// It says `hello` as soon as it is connected, as the agent wants it within a few
/// seconds, and waits for the answer a while at most (`TimeLimit`, through
/// `DaemonLine.read`). What comes after it is read in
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

    func connect() async throws(CatalogTrouble) -> ConnectedAgent {
        disconnect()

        let descriptor: Int32

        do throws(SessionSocketError) {
            descriptor = try SessionSocket.connect(to: path)
        } catch {
            throw .notListening(error.message)
        }

        guard let transport = DescriptorTransport(socket: descriptor, log: .ofTheDaemon) else {
            throw .notListening("no descriptor is left for the connection")
        }

        transport.send(DaemonLine.encoded(CatalogRequest.hello()))

        let greeting: AgentGreeting

        do throws(CatalogTrouble) {
            greeting = try await Self.greet(on: transport, within: helloLimit)
        } catch {
            transport.close()

            throw error
        }

        self.transport = transport

        let (lines, continuation) = AsyncStream.makeStream(of: AgentLine.self)

        // The agent says nothing after its `hello` until it is asked: what is read
        // from here on starts with the next line.
        Task {
            var reader = DaemonLineReader(transport.received, maxLength: DaemonLineReader.longLength)

            while case .line(let line) = await reader.next() {
                if let read = AgentLine(line) {
                    continuation.yield(read)
                }
            }

            transport.close()
            continuation.finish()
        }

        return ConnectedAgent(greeting: greeting, lines: lines)
    }

    /// Reads the answer to `hello`, a while at most, and checks it: an agent with no
    /// version of the catalog's protocol in common, whether it says so or the app
    /// finds it, is older, when its newest version is below this app's least, or
    /// newer. An agent before 0.1.6 answers this app's `hello` (3) with a refusal and
    /// its own versions (2, or 1 before 0.1.4), and is older.
    ///
    /// - Returns: What the agent said of itself.
    static func greet(on transport: DescriptorTransport, within limit: Duration) async throws(CatalogTrouble) -> AgentGreeting {
        let first = await DaemonLine.read(from: transport.received, within: limit)

        guard case .line(let line) = first else {
            throw .noAnswer
        }

        guard let hello = DaemonLine.decoded(CatalogReply.self, from: line) else {
            throw .unreadable
        }

        if let version = hello.catalog, CatalogVersion.current.spoken(with: version) == nil {
            throw version.version < CatalogVersion.current.minVersion ? .olderVersion : .otherVersion
        }

        if let status = hello.status, status != SessionExitStatus.done {
            throw .refused(status: status, message: hello.message ?? "")
        }

        // Every agent that keeps a catalog says its versions: one that says none
        // is older than any.
        guard hello.catalog != nil else {
            throw .olderVersion
        }

        return AgentGreeting(hello)
    }

    func send(_ request: CatalogRequest) {
        transport?.send(DaemonLine.encoded(request))
    }

    func disconnect() {
        transport?.close()
        transport = nil
    }
}
