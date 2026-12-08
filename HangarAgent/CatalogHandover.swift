//
//  CatalogHandover.swift
//  Hangar Agent
//

import HangarRelay

/// A daemon that finds the catalog's lock held asks the agent that holds it, on the
/// agent's socket, to hand the catalog over: `hello`, and `retire` when its own build
/// number (`CFBundleVersion`) is higher. An agent never takes the catalog from a newer
/// one or an equal one: it leaves it, and exits with 0. The other side is
/// `DaemonCatalog+Retiring.swift`.
nonisolated enum CatalogHandover {
    /// How long the agent that holds the lock has to listen: it may be starting.
    static let connectTime = Duration.seconds(3)

    /// How long the hand-over may take, from `hello` to the answer to `retire`:
    /// longer than the agent that hands over waits for the changes it answers.
    static let answerTime = Duration.seconds(30)

    /// Asks the agent on the socket to hand the catalog over, and says whether it
    /// did: it let the lock go, and removed its socket.
    ///
    /// - Parameter agent: This agent's build number.
    static func takeOver(socket: String, agent: Int, log: SessionLog) async -> Bool {
        guard let transport = await connect(to: socket) else {
            log.notice("The agent that keeps the catalog does not answer on \(socket), and keeps it")

            return false
        }

        defer {
            transport.close()
        }

        let handedOver = await TimeLimit.result(within: answerTime) {
            await converse(on: transport, agent: agent, log: log)
        }

        guard let handedOver else {
            log.error("The agent that keeps the catalog did not hand it over in time")

            return false
        }

        return handedOver
    }

    /// Says `hello`, and `retire` when this agent is newer, and says whether the
    /// catalog was handed over.
    private static func converse(on transport: DescriptorTransport, agent: Int, log: SessionLog) async -> Bool {
        var reader = DaemonLineReader(transport.received, maxLength: DaemonLineReader.longLength)

        transport.send(DaemonLine.encoded(CatalogRequest.hello()))

        guard let hello = await reply(from: &reader), (hello.status ?? SessionExitStatus.done) == SessionExitStatus.done else {
            log.notice("The agent that keeps the catalog does not speak with this one, and keeps it")

            return false
        }

        let theirs = hello.agent ?? 0

        guard agent > theirs else {
            log.notice("The agent of build number \(theirs) keeps the catalog: this one, \(agent), is not newer, and leaves it to it")

            return false
        }

        transport.send(DaemonLine.encoded(CatalogRequest.retire(id: 1, agent: agent)))

        guard let answer = await reply(from: &reader), answer.status == SessionExitStatus.done else {
            log.error("The agent of build number \(theirs) did not hand the catalog over to this one, \(agent)")

            return false
        }

        log.notice("The agent of build number \(theirs) handed the catalog over to this one, \(agent)")

        return true
    }

    private static func reply(from reader: inout DaemonLineReader) async -> CatalogReply? {
        guard case .line(let line) = await reader.next() else {
            return nil
        }

        return DaemonLine.decoded(CatalogReply.self, from: line)
    }

    /// A connection to the socket, tried again for a moment while nothing listens.
    private static func connect(to socket: String) async -> DescriptorTransport? {
        let until = ContinuousClock.now + connectTime

        while true {
            do throws(SessionSocketError) {
                return DescriptorTransport(socket: try SessionSocket.connect(to: socket))
            } catch {
                guard ContinuousClock.now < until else {
                    return nil
                }
            }

            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}
