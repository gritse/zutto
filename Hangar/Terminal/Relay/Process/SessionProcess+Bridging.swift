//
//  SessionProcess+Bridging.swift
//  Hangar
//

import Foundation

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
    /// A session is this user's or it is not connected to: whoever else made a
    /// socket at the path, where the folder is one that others can write to as `/tmp`
    /// is, would otherwise be typed to.
    ///
    /// - Returns: The status to exit with: `EX_UNAVAILABLE` when no session listens
    ///   there, which tells whoever asked through `ssh` that the host was reached and
    ///   the session is gone, `EX_TEMPFAIL` when a session is there and does not
    ///   answer, and `EX_NOPERM` when what listens there is another user's.
    static func connect(to path: String, log: SessionLog) async -> Int32 {
        // Writing to a side that is gone must not end the program.
        signal(SIGPIPE, SIG_IGN)

        let socket: Int32

        do throws(SessionSocketError) {
            socket = try SessionSocket.connect(to: path)
        } catch .noSession {
            say("hangar-session: no session listens on \(path)\n")

            return EX_UNAVAILABLE
        } catch .noAnswer {
            say("hangar-session: the session on \(path) does not answer\n")

            return EX_TEMPFAIL
        } catch {
            say("hangar-session: \(error.message)\n")

            return EX_UNAVAILABLE
        }

        // Asked before anything is passed on: nothing is said to a stranger.
        guard let peer = SessionSocket.peer(of: socket) else {
            close(socket)
            say("hangar-session: no session listens on \(path)\n")

            return EX_UNAVAILABLE
        }

        guard peer.uid == getuid() else {
            close(socket)
            say("hangar-session: what listens on \(path) is another user's, and is not connected to\n")

            return EX_NOPERM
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

        let window = DescriptorTransport(reading: endedIfADevice(streams.input), writing: streams.output, log: log)

        await pass(between: window, and: session)

        return EXIT_SUCCESS
    }

    /// The descriptor the window's bytes are read from, or in its place one that is
    /// at its end, when the descriptor is a device: the null device, which is what
    /// `connect < /dev/null` and a program started without an input have there.
    ///
    /// Nothing can be read from the null device, and its end has to be seen all the
    /// same, or `connect` holds the session it connected to for good. On Linux
    /// nothing says when a device can be read (`DescriptorWatch`): seen there,
    /// `connect` to a session with the null device as its input never ended. A
    /// terminal, which is a device too, was refused before this.
    ///
    /// - Returns: The descriptor to read, which the caller owns as it owned the one
    ///   it handed in.
    static func endedIfADevice(_ descriptor: Int32) -> Int32 {
        var status = stat()

        guard fstat(descriptor, &status) == 0, status.st_mode & S_IFMT == S_IFCHR else {
            return descriptor
        }

        // A pipe nobody writes to is at its end from the start.
        guard let (reading, writing) = SessionStarter.pipeAboveTheStandardThree() else {
            return descriptor
        }

        close(writing)
        close(descriptor)

        return reading
    }

    /// Passes what each transport receives on to the other, until one of them ends.
    /// The other is then closed, once what was passed to it has been written, and
    /// this returns when both are over.
    ///
    /// - Parameter drainTimeout: How long what was passed on last has to leave.
    static func pass(
        between first: any WireTransport,
        and second: any WireTransport,
        drainTimeout: Duration = SessionTimes.usual.drain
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

        // What was passed on last is given a while to leave. A side that does not
        // read holds nothing up for longer.
        _ = await TimeLimit.finishes(within: drainTimeout) {
            await first.drained()
            await second.drained()
        }
    }
}
