//
//  KeeperHello.swift
//  Zutto
//

/// Asking the agent that keeps the catalog who it is: the pinned `hello`
/// (`CatalogRequest.handoverHello`) on the agent's socket, and the order its answer
/// says (`AgentOrder`). A daemon that finds the catalog kept asks it so before it asks
/// the keeper to hand the catalog over (`CatalogHandover`), and so does
/// `zutto-session connect` on Linux before it decides whether to start a newer
/// agent (`AgentStart`).
public nonisolated enum KeeperHello {
    /// What the keeper said of itself.
    public enum Answer: Equatable, Sendable {
        /// It answered, with its place in the order.
        case order(AgentOrder)

        /// It answered without a build number: it cannot be ordered.
        case noNumber

        /// Nothing listens, it said nothing in time, or it refused the `hello`. An
        /// agent that knows `retire` answers the pinned `hello` whatever versions
        /// it speaks, also one with no version in common with it (from 0.1.4).
        case noAnswer
    }

    /// Says the pinned `hello` on a connection to the keeper and reads its answer.
    ///
    /// - Returns: The answer, or `nil` when none came that can be read, or it
    ///   refused. An agent with no version in common with the pinned `hello`
    ///   answers it all the same (`CatalogVersion.handover`).
    public static func exchange(on transport: DescriptorTransport, reading reader: inout DaemonLineReader) async -> CatalogReply? {
        transport.send(DaemonLine.encoded(CatalogRequest.handoverHello))

        guard case .line(let line) = await reader.next(), let hello = DaemonLine.decoded(CatalogReply.self, from: line) else {
            return nil
        }

        guard (hello.status ?? SessionExitStatus.done) == SessionExitStatus.done else {
            return nil
        }

        return hello
    }

    /// Asks the agent on the socket who it is, once, within a limit, and ends the
    /// connection.
    public static func ask(_ socket: String, within limit: Duration) async -> Answer {
        let descriptor: Int32

        do throws(SessionSocketError) {
            descriptor = try SessionSocket.connect(to: socket)
        } catch {
            return .noAnswer
        }

        guard let transport = DescriptorTransport(socket: descriptor) else {
            return .noAnswer
        }

        // The time is up when the connection is closed: what is being read ends.
        let timeLimit = Task {
            guard (try? await Task.sleep(for: limit)) != nil else {
                return
            }

            transport.close()
        }

        defer {
            timeLimit.cancel()
            transport.close()
        }

        var reader = DaemonLineReader(transport.received, maxLength: DaemonLineReader.longLength)

        guard let hello = await exchange(on: transport, reading: &reader) else {
            return .noAnswer
        }

        return AgentOrder(number: hello.agent, installed: hello.installed).map(Answer.order) ?? .noNumber
    }
}
