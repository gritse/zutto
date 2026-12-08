//
//  CatalogHandover.swift
//  Hangar Agent
//

import HangarRelay

/// A daemon that finds the catalog's lock held asks the agent that holds it, on the
/// agent's socket, to hand the catalog over: `hello` (the pinned one,
/// `CatalogRequest.handoverHello`), and `retire` when this agent comes after it in
/// `AgentOrder`. What came of one try is an `Outcome`; what is done about it is
/// `SessionDaemon+TakingOver.swift`'s. The other side is
/// `DaemonCatalog+Retiring.swift`.
nonisolated enum CatalogHandover {
    /// What came of asking once.
    enum Outcome: Equatable, Sendable {
        /// The keeper is as new as this agent or newer: it keeps the catalog.
        case kept

        /// The keeper let the lock go and removed its socket.
        case handedOver

        /// `retire` was sent, and no answer came: the connection ended, or the time
        /// was up. The keeper may have let the lock go all the same.
        case retireUnanswered

        /// The keeper refused `retire`, or hands the catalog over to another agent
        /// already: whoever holds the lock next is asked again.
        case askAgain

        /// Nobody answered `hello`: nothing listens, it said nothing in time, or it
        /// speaks no version in common.
        case noAnswer
    }

    /// How long each part may take. A test makes them short.
    struct Times: Sendable {
        /// How long the agent that holds the lock has to listen: it may be starting.
        var connect = Duration.seconds(3)

        /// How long the whole exchange may take, from `hello` to the answer to
        /// `retire`: longer than the agent that hands over waits for what it
        /// answers and ends first.
        var answer = Duration.seconds(30)

        /// How many times the lock is tried after a hand-over, and how far apart.
        var retakes = 30
        var retakePause = Duration.milliseconds(100)

        /// How many times whoever holds the lock is asked, and how far apart.
        var rounds = 5
        var roundPause = Duration.milliseconds(500)

        /// How long after the lock was found held it is tried once more before
        /// anyone is asked: `hangar-session connect` holds it shared for a moment to
        /// see whether an agent keeps it.
        var lockAgain = Duration.milliseconds(10)

        static let usual = Times()
    }

    /// Asks the agent on the socket, once, to hand the catalog over.
    ///
    /// - Parameter order: This agent's place in the order, or `nil` when its number
    ///   cannot be read: it then never asks for the catalog.
    static func ask(socket: String, order: AgentOrder?, times: Times, log: SessionLog) async -> Outcome {
        guard let transport = await connect(to: socket, within: times.connect) else {
            log.notice("Nothing answers on \(socket), where the agent that keeps the catalog listens")

            return .noAnswer
        }

        // The time is up when the connection is closed: what is being read ends.
        let timeLimit = Task {
            guard (try? await Task.sleep(for: times.answer)) != nil else {
                return
            }

            transport.close()
        }

        defer {
            timeLimit.cancel()
            transport.close()
        }

        return await converse(on: transport, order: order, log: log)
    }

    /// Says `hello`, and `retire` when this agent comes after the keeper.
    private static func converse(on transport: DescriptorTransport, order: AgentOrder?, log: SessionLog) async -> Outcome {
        var reader = DaemonLineReader(transport.received, maxLength: DaemonLineReader.longLength)

        transport.send(DaemonLine.encoded(CatalogRequest.handoverHello))

        guard let hello = await reply(from: &reader), (hello.status ?? SessionExitStatus.done) == SessionExitStatus.done else {
            log.notice("The agent that keeps the catalog did not answer hello, or speaks no version in common")

            return .noAnswer
        }

        let theirs = AgentOrder(number: hello.agent, installed: hello.installed)

        guard let order, theirs.map({ order > $0 }) ?? true else {
            log.notice("The agent that keeps the catalog (\(theirs?.description ?? "no number")) is as new as this one (\(order?.description ?? "no number")) or newer, and keeps it")

            return .kept
        }

        transport.send(DaemonLine.encoded(CatalogRequest.retire(id: 1, agent: order.number, installed: order.installed)))

        guard let answer = await reply(from: &reader) else {
            log.error("The agent that keeps the catalog (\(theirs?.description ?? "no number")) did not answer retire")

            return .retireUnanswered
        }

        guard answer.status == SessionExitStatus.done else {
            log.notice("The agent that keeps the catalog did not hand it over: status \(answer.status ?? -1), \(answer.message ?? "")")

            return .askAgain
        }

        log.notice("The agent of order \(theirs?.description ?? "no number") handed the catalog over to this one, \(order)")

        return .handedOver
    }

    private static func reply(from reader: inout DaemonLineReader) async -> CatalogReply? {
        guard case .line(let line) = await reader.next() else {
            return nil
        }

        return DaemonLine.decoded(CatalogReply.self, from: line)
    }

    /// A connection to the socket, tried again for a while while nothing listens.
    private static func connect(to socket: String, within limit: Duration) async -> DescriptorTransport? {
        let until = ContinuousClock.now + limit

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
