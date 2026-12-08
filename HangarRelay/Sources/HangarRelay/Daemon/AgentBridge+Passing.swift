//
//  AgentBridge+Passing.swift
//  Hangar
//

import Foundation
import Synchronization

// Passing the bytes once connected. Unlike a session's `connect`, the end of the
// client's input does not close the connection: the agent reads its end once what was
// passed was written, answers what it was asked before, and closes. So
// `echo '{"ask":"hello",…}' | hangar-session connect` gets its answer.

extension AgentBridge {
    /// Which side ended first.
    enum FirstEnd {
        case none, input, agent
    }

    /// Which side ended first, as both sides' tasks note it.
    final class Ends: Sendable {
        private let state = Mutex(FirstEnd.none)

        /// The side that ended first.
        var firstSide: FirstEnd {
            state.withLock { $0 }
        }

        /// Notes a side as the first to end, unless one was, and says whether it is.
        func claim(_ side: FirstEnd) -> Bool {
            state.withLock { first in
                guard first == .none else {
                    return false
                }

                first = side

                return true
            }
        }
    }

    /// Passes bytes between the standard input and output and the agent's
    /// connection, until both are over.
    ///
    /// - Parameter descriptor: The connection, which this owns from here on.
    static func pass(_ descriptor: Int32, name: String, log: SessionLog) async -> Int32 {
        // Kept to say "nothing more" on, whatever the transport did with its own.
        let control = fcntl(descriptor, F_DUPFD_CLOEXEC, 3)

        defer {
            if control >= 0 {
                close(control)
            }
        }

        let streams: StandardStreams

        do {
            streams = try StandardStreams.take()
        } catch {
            close(descriptor)
            SessionProcess.say("\(name): \(error.message)\n")

            return SessionExitStatus.systemFailure
        }

        guard control >= 0, let agent = DescriptorTransport(socket: descriptor, log: log) else {
            return SessionExitStatus.systemFailure
        }

        let client = DescriptorTransport(reading: SessionProcess.endedIfADevice(streams.input), writing: streams.output, log: log)
        let ends = Ends()

        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                for await bytes in client.received {
                    agent.send(bytes)
                }

                guard ends.claim(.input) else {
                    return
                }

                // What the client sent last is written, then the agent reads the end.
                _ = await TimeLimit.finishes(within: SessionTimes.usual.drain) {
                    await agent.drained()
                }

                shutdown(control, SHUT_WR)
            }

            group.addTask {
                for await bytes in agent.received {
                    client.send(bytes)
                }

                _ = ends.claim(.agent)

                agent.close()
                client.close()
            }
        }

        _ = await TimeLimit.finishes(within: SessionTimes.usual.drain) {
            await client.drained()
        }

        return ends.firstSide == .agent ? endedByTheAgent : SessionExitStatus.done
    }
}
