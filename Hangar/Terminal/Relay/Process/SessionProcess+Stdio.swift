//
//  SessionProcess+Stdio.swift
//  Hangar
//

import Darwin

// `hangar-session stdio`: serving one window over the standard input and output, and
// ending with it, the shell included. This is how a tab's session ran before sessions
// outlived the app, and it stays until tabs run in sessions that do. A test calls
// `serve` with pipes of its own and a stream of signals it feeds, in its own process.

extension SessionProcess {
    /// Takes the protocol off the standard descriptors, and serves one window over
    /// what was there. SIGTERM and SIGHUP end the process, and its shell with it.
    static func serveOverStandardStreams(log: SessionLog) async -> Int32 {
        // Writing to a window that is gone, or to a shell that is, must not end the
        // process. This covers SwiftTerm's writes to the pty too.
        signal(SIGPIPE, SIG_IGN)

        let streams: StandardStreams

        do {
            streams = try StandardStreams.take()
        } catch {
            log.error("The session process could not start: \(error.message)")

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

    /// How the connection of a session process came to its end.
    private enum StdioEnding {
        /// The server is done: the window let go, went away, or could not be read.
        case connectionEnded

        /// A signal of this number arrived.
        case signalled(Int32)

        /// The stream of signals ended, which is no signal.
        case signalsEnded
    }

    /// How long what was sent to the window last has to leave before it is given up.
    private static let drainTimeout = Duration.seconds(5)

    /// How long the shell has to end: the three seconds it has after the hangup before
    /// it is killed, the five SwiftTerm then reads what it left, and a margin.
    private static let shellTimeout = Duration.seconds(10)

    /// How often a shell that is ending is looked at.
    private static let shellLook = Duration.milliseconds(50)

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
        log: SessionLog
    ) async -> Int32 {
        let transport = DescriptorTransport(reading: reading, writing: writing, log: log)
        let server = SessionServer(session: session, log: log)

        // Hands on what the session tells until the session is let go of, below.
        Task {
            await server.run()
        }

        let signal = await withTaskGroup(of: StdioEnding.self) { group -> Int32? in
            group.addTask {
                await server.serve(transport)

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

                    log.notice("Signal \(number) arrived: the shell is ended, and the connection closed")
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

        // Nothing more comes out, which ends the task that handed it on.
        session.close()

        guard let signal else {
            return EXIT_SUCCESS
        }

        return 128 + signal
    }

    /// Waits for what was sent last to leave, the reason the connection ended among
    /// it, and gives up after a while: a window that does not read holds nothing up.
    private static func drain(_ transport: DescriptorTransport, log: SessionLog) async {
        let givingUp = Task {
            do {
                try await Task.sleep(for: drainTimeout)
            } catch {
                return
            }

            log.error("What was sent to the window last did not leave in time, and is given up")
            transport.cut()
        }

        await transport.drained()

        givingUp.cancel()
    }

    /// Waits for the shell to be gone. The process stays for it, because what kills a
    /// shell that ignores the hangup runs in this process (`ShellPty`).
    private static func waitForShell(of session: RelaySession, log: SessionLog) async {
        let deadline = ContinuousClock.now + shellTimeout

        while session.isRunning {
            guard ContinuousClock.now < deadline else {
                log.error("The shell did not end in time, and is left behind")

                return
            }

            try? await Task.sleep(for: shellLook)
        }
    }
}
