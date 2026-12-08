//
//  AgentBridge+Passing.swift
//  Hangar
//

import Foundation
import Synchronization

// Passing the bytes once connected. Unlike a session's `connect`, the end of the
// client's input does not close the connection: the agent reads its end once what was
// passed was written, answers what it was asked before, and closes, which is waited
// for a while. So `echo '{"ask":"hello",…}' | hangar-session connect` gets its answer.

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

    /// Passes bytes between the client's descriptors and the agent's connection,
    /// until both are over, or the agent did not end within `afterInput` of the
    /// client's input.
    ///
    /// - Parameters:
    ///   - descriptor: The agent's connection, which this owns from here on.
    ///   - input: Where the client's bytes are read, which this owns.
    ///   - output: Where the agent's bytes go, which this owns.
    /// - Returns: 0 when the client's input ended first, 76 when the agent ended first.
    static func pass(_ descriptor: Int32, input: Int32, output: Int32, name: String, times: Times, log: SessionLog) async -> Int32 {
        // Kept to say "nothing more" on, whatever the transport did with its own.
        let control = fcntl(descriptor, F_DUPFD_CLOEXEC, 3)

        guard control >= 0 else {
            SessionProcess.say("\(name): the connection's descriptor could not be duplicated: \(String(cString: strerror(errno)))\n")
            close(descriptor)

            return SessionExitStatus.systemFailure
        }

        defer {
            close(control)
        }

        guard let agent = DescriptorTransport(socket: descriptor, log: log) else {
            SessionProcess.say("\(name): the connection could not be set up\n")

            return SessionExitStatus.systemFailure
        }

        let client = DescriptorTransport(reading: input, writing: output, log: log)
        let ends = Ends()

        await withTaskGroup(of: FirstEnd.self) { group in
            group.addTask {
                for await bytes in client.received {
                    agent.send(bytes)
                }

                guard ends.claim(.input) else {
                    return .input
                }

                // What the client sent last is written, then the agent reads the end
                // and is given a while to answer and close.
                _ = await TimeLimit.finishes(within: SessionTimes.usual.drain) {
                    await agent.drained()
                }

                shutdown(control, SHUT_WR)

                try? await Task.sleep(for: times.afterInput)

                agent.close()

                return .input
            }

            group.addTask {
                for await bytes in agent.received {
                    client.send(bytes)
                }

                _ = ends.claim(.agent)

                agent.close()
                client.close()

                return .agent
            }

            // The agent's end ends the wait for it.
            for await side in group where side == .agent {
                group.cancelAll()
            }
        }

        _ = await TimeLimit.finishes(within: SessionTimes.usual.drain) {
            await client.drained()
        }

        return ends.firstSide == .agent ? endedByTheAgent : SessionExitStatus.done
    }
}
