//
//  SessionProcess+Bridging.swift
//  Hangar
//

import Darwin

// `hangar-session connect`: passing bytes between the standard input and output and a
// session's socket, both ways, as they are. It knows nothing of frames.
//
// ```
// window ── stdin ──► hangar-session connect ──► socket ──► session
//        ◄─ stdout ──                        ◄──
// ```
//
// This is what carries the protocol to a session on another host, through `ssh` (0.5):
// `ssh host hangar-session connect <socket>`. On the same Mac the app connects to the
// socket itself, and nothing in the app runs this yet. A test does.

extension SessionProcess {
    /// Connects to the session that listens at a path, and passes bytes between it
    /// and the standard input and output until either side ends.
    ///
    /// - Returns: The status to exit with: `EX_UNAVAILABLE` when no session listens
    ///   there, which tells whoever asked through `ssh` that the host was reached and
    ///   the session is gone.
    static func connect(to path: String, log: SessionLog) async -> Int32 {
        // Writing to a side that is gone must not end the program.
        signal(SIGPIPE, SIG_IGN)

        let socket: Int32

        do throws(SessionSocketError) {
            socket = try SessionSocket.connect(to: path)
        } catch .noSession {
            say("hangar-session: no session listens on \(path)\n")

            return EX_UNAVAILABLE
        } catch {
            say("hangar-session: \(error.message)\n")

            return EX_UNAVAILABLE
        }

        let streams: StandardStreams

        do {
            streams = try StandardStreams.take()
        } catch {
            close(socket)
            say("hangar-session: \(error.message)\n")

            return EX_OSERR
        }

        guard let session = DescriptorTransport(socket: socket, log: log) else {
            return EX_OSERR
        }

        let window = DescriptorTransport(reading: streams.input, writing: streams.output, log: log)

        await pass(between: window, and: session)

        return EXIT_SUCCESS
    }

    /// Passes what each transport receives on to the other, until one of them ends.
    /// The other is then closed, once what was passed to it has been written, and
    /// this returns when both are over.
    ///
    /// - Parameter drainTimeout: How long what was passed on last has to leave.
    static func pass(
        between first: any WireTransport,
        and second: any WireTransport,
        drainTimeout: Duration = Times.usual.drain
    ) async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                for await bytes in first.received {
                    second.send(bytes)
                }

                // What the first side sent last is written before the end.
                second.close()
            }

            group.addTask {
                for await bytes in second.received {
                    first.send(bytes)
                }

                first.close()
            }
        }

        let (results, result) = AsyncStream.makeStream(of: Void.self)

        // Not awaited directly: a side that does not read would hold this up for good.
        Task {
            await first.drained()
            await second.drained()

            result.yield()
        }

        let givingUp = Task {
            do {
                try await Task.sleep(for: drainTimeout)
            } catch {
                return
            }

            result.yield()
        }

        for await _ in results {
            break
        }

        givingUp.cancel()
    }
}
