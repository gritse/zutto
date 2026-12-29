//
//  AgentChannel.swift
//  Zutto
//

import ZuttoRelay

/// The connection to the Zutto Agent that keeps this Mac's catalog, on the agent's
/// socket of this build kind (`AgentSocket`), whichever copy's daemon listens there.
///
/// It says `hello` as soon as it is connected, as the agent wants it within a few
/// seconds, and waits for the answer a while at most (`AgentGreeting.read`: `TimeLimit`,
/// through `DaemonLine.read`). What comes after it is read in a task of its own, line
/// by line (`AgentLine.lines`: `DaemonLineReader`, up to the long length a connection
/// that said `hello` with a version may have), and handed on as it comes. A line that
/// cannot be read is skipped; one that is too long ends the connection, as the lines
/// after it cannot be told apart.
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

    /// The agent is on this Mac: there is no machine to reach first.
    func connect(onReached: (_ isSameConnection: Bool) -> Void) async throws(CatalogTrouble) -> ConnectedAgent {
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
            greeting = try await AgentGreeting.read(from: transport, within: helloLimit)
        } catch {
            transport.close()

            throw error
        }

        self.transport = transport

        // The agent says nothing after its `hello` until it is asked: what is read
        // from here on starts with the next line.
        return ConnectedAgent(greeting: greeting, lines: AgentLine.lines(of: transport))
    }

    func send(_ request: CatalogRequest) {
        transport?.send(DaemonLine.encoded(request))
    }

    func disconnect() {
        transport?.close()
        transport = nil
    }
}
