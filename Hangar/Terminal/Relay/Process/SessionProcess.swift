//
//  SessionProcess.swift
//  Hangar
//

import Darwin
import Foundation

/// What `hangar-session` does, from its arguments to the status it exits with. The
/// program's `main` only calls `run` and exits with what it returns, so that all of it
/// is here, where tests reach it.
///
/// A session process holds one tab's shell and serves one window, over its standard
/// input and output. It ends when that connection does, or when it is told to with
/// SIGTERM or SIGHUP, and its shell ends with it: at this step a session does not
/// outlive its window (issue 57).
///
/// What it exits with: 0 when the connection ended, `EX_USAGE` when it was started the
/// wrong way, `EX_OSERR` when its descriptors could not be set up, and 128 plus the
/// signal's number when a signal ended it. What a window sent that could not be read
/// is no exit status: it is logged, and the window is told in the protocol's `CLOSE`.
nonisolated enum SessionProcess {
    /// How the connection of a session process came to its end.
    private enum Ending {
        /// The server is done: the window let go, went away, or could not be read.
        case connectionEnded

        /// A signal of this number arrived.
        case signalled(Int32)

        /// The stream of signals ended, which is no signal.
        case signalsEnded
    }

    static let usage = "usage: hangar-session stdio\n"

    /// How long what was sent to the window last has to leave before it is given up.
    private static let drainTimeout = Duration.seconds(5)

    /// How long the shell has to end: the three seconds it has after the hangup before
    /// it is killed, the five SwiftTerm then reads what it left, and a margin.
    private static let shellTimeout = Duration.seconds(10)

    /// How often a shell that is ending is looked at.
    private static let shellLook = Duration.milliseconds(50)

    /// Runs the program.
    ///
    /// - Parameters:
    ///   - arguments: The command line, with the program's own name first.
    ///   - log: Takes what happens, in words for a log: reasons and numbers, never
    ///     what was typed or printed, nor the environment.
    /// - Returns: The status to exit with.
    static func run(arguments: [String], log: @escaping @Sendable (String) -> Void) async -> Int32 {
        // Frames must never go to a terminal, nor be read from one: started by hand,
        // the program says how it is started and does nothing.
        guard arguments.dropFirst().elementsEqual(["stdio"]), isatty(STDIN_FILENO) == 0 else {
            FileHandle.standardError.write(Data(usage.utf8))

            return EX_USAGE
        }

        // Writing to a window that is gone, or to a shell that is, must not end the
        // process. This covers SwiftTerm's writes to the pty too.
        signal(SIGPIPE, SIG_IGN)

        let streams: StandardStreams

        do {
            streams = try StandardStreams.take()
        } catch {
            log("The session process could not start: \(error.message)")

            return EX_OSERR
        }

        // The signals are ignored and watched: what they do is decided in `serve`.
        // The shell does not inherit that: SwiftTerm resets every signal in the
        // forked child before it starts the shell (`Pty.swift` 113–131 at `6d86d9f`).
        signal(SIGTERM, SIG_IGN)
        signal(SIGHUP, SIG_IGN)

        return await serve(
            reading: streams.input,
            writing: streams.output,
            session: RelaySession(),
            signals: SignalStream.of([SIGTERM, SIGHUP]),
            log: log
        )
    }

    /// Serves one window over two descriptors until the connection ends or a signal
    /// arrives, then ends the shell, and stays until what was said last has left and
    /// the shell is gone, each for a bounded time.
    ///
    /// - Parameters:
    ///   - reading: The descriptor the window's requests arrive on.
    ///   - writing: The descriptor what the session tells goes out on.
    ///   - signals: The signals that end the process, as they arrive.
    /// - Returns: The status to exit with.
    static func serve(
        reading: Int32,
        writing: Int32,
        session: RelaySession,
        signals: AsyncStream<Int32>,
        log: @escaping @Sendable (String) -> Void
    ) async -> Int32 {
        let transport = DescriptorTransport(reading: reading, writing: writing, log: log)
        let server = SessionServer(session: session, transport: transport, log: log)

        let signal = await withTaskGroup(of: Ending.self) { group -> Int32? in
            group.addTask {
                await server.run()

                return .connectionEnded
            }

            group.addTask {
                for await number in signals {
                    return .signalled(number)
                }

                return .signalsEnded
            }

            var signal: Int32?

            for await ending in group {
                switch ending {
                // Closing the connection ends what the server reads, so it comes to
                // its end the way it always does.
                case .signalled(let number):
                    signal = number

                    log("Signal \(number) arrived: the shell is ended, and the connection closed")
                    session.terminate()
                    transport.close()

                // Nobody waits for a signal any more.
                case .connectionEnded:
                    group.cancelAll()

                case .signalsEnded:
                    break
                }
            }

            return signal
        }

        // At this step a session ends with its window: a shell the window did not
        // end, because it went without a word, is ended here.
        session.terminate()

        await drain(transport, log: log)
        await waitForShell(of: session, log: log)

        guard let signal else {
            return EXIT_SUCCESS
        }

        return 128 + signal
    }

    /// Waits for what was sent last to leave, the reason the connection ended among
    /// it, and gives up after a while: a window that does not read holds nothing up.
    private static func drain(_ transport: DescriptorTransport, log: @escaping @Sendable (String) -> Void) async {
        let givingUp = Task {
            do {
                try await Task.sleep(for: drainTimeout)
            } catch {
                return
            }

            log("What was sent to the window last did not leave in time, and is given up")
            transport.cut()
        }

        await transport.drained()

        givingUp.cancel()
    }

    /// Waits for the shell to be gone. The process stays for it, because what kills a
    /// shell that ignores the hangup runs in this process (`ShellPty`).
    private static func waitForShell(of session: RelaySession, log: @Sendable (String) -> Void) async {
        let deadline = ContinuousClock.now + shellTimeout

        while session.isRunning {
            guard ContinuousClock.now < deadline else {
                log("The shell did not end in time, and is left behind")

                return
            }

            try? await Task.sleep(for: shellLook)
        }
    }
}
