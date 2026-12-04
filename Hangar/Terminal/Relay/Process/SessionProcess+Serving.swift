//
//  SessionProcess+Serving.swift
//  Hangar
//

import Darwin

// `hangar-session serve`: being a session. It listens on its socket, serves one window
// after another, and goes on while it has a shell that runs or a window.
//
// Everything that happens to a session arrives in one stream, and is taken one at a
// time: a connection waits, the server tells of its window and its shell, a signal
// arrives, the time a first window has ran out, a look at the socket is due. Nothing
// is looked at over and over to find out. When the session is done is decided by a
// value (`SessionLifetime`), and how it then comes to its end is in
// `SessionProcess+Ending.swift`.
//
// A test calls `serve(listener:session:signals:times:log:)` in its own process, with a
// listener in a folder of its own, a shell that starts nothing, signals it feeds, and
// short times.

extension SessionProcess {
    /// What happens to a session.
    enum Happening: Sendable {
        /// A connection may be waiting on the socket.
        case connectionWaits

        /// The server told of the session's window or its shell.
        case told(SessionServerEvent)

        /// A signal of this number arrived.
        case signalled(Int32)

        /// The time a first window has to come ran out.
        case firstWindowTimeRanOut

        /// A session without a window is due a look at its socket.
        case socketCheckDue

        /// The time a shell has to end, once it was told to, ran out.
        case shellTimeRanOut
    }

    /// How a session came to be done.
    enum Ending: Sendable {
        /// It has neither a shell that runs nor a window.
        case done(SessionLifetime.End)

        /// It was told to end, with SIGTERM.
        case terminated

        /// Nothing more can happen to it: what it was told through has ended.
        case nothingMoreHappens
    }

    /// Becomes a session: listens on the socket and serves until the session is done.
    ///
    /// It changes the whole process it is called in: the folder it is in, and what
    /// signals do. So it is for `hangar-session` alone.
    ///
    /// - Parameters:
    ///   - path: The socket's absolute path.
    ///   - readyDescriptor: Where the session says that it listens, or why it cannot,
    ///     to whoever started it. Without one it says so in its log alone.
    /// - Returns: The status to exit with.
    static func serve(socket path: String, readyDescriptor: Int32?, log: SessionLog) async -> Int32 {
        // The descriptor was handed down for the one line, and is not the shell's.
        if let readyDescriptor {
            DescriptorFlags.setCloseOnExec(readyDescriptor)
        }

        // A session holds no folder: the one it was started in can be removed, or
        // be on a volume that goes away.
        chdir("/")

        // Writing to a window that is gone, or to a shell that is, must not end the
        // session. This covers SwiftTerm's writes to the pty too.
        signal(SIGPIPE, SIG_IGN)

        // A hangup ends nothing, for good. SIGTERM and SIGUSR1 are ignored and
        // watched: what they do is decided below. The shell inherits none of it:
        // SwiftTerm resets every signal in the forked child before it starts the
        // shell (`Pty.swift` 113–131 at `6d86d9f`).
        signal(SIGHUP, SIG_IGN)
        signal(SIGTERM, SIG_IGN)
        signal(SIGUSR1, SIG_IGN)

        // Watched from before the session says that it listens: whoever started it
        // may tell it to end the moment it has, and a signal that arrives while
        // nobody watches is one that was ignored.
        let signals = SignalStream.of([SIGTERM, SIGUSR1])

        let listener: SessionListener

        do throws(SessionSocketError) {
            listener = try SessionListener(path: path, log: log)
        } catch {
            log.error("The session cannot listen on \(path): \(error.message)")
            say(.failed(error.message), on: readyDescriptor)

            return EX_UNAVAILABLE
        }

        say(.ready, on: readyDescriptor)
        log.notice("The session listens on \(path)")

        return await serve(listener: listener, session: RelaySession(), signals: signals, log: log)
    }

    /// Serves the windows that connect to a listener, one after another, until the
    /// session is done, and then comes to its end.
    ///
    /// - Parameters:
    ///   - signals: SIGTERM, which ends the session, and SIGUSR1, at which it looks
    ///     whether its socket's file is still there, as they arrive.
    ///   - times: How long the session waits for what decides its life.
    /// - Returns: The status to exit with.
    static func serve(
        listener: SessionListener,
        session: RelaySession,
        signals: AsyncStream<Int32>,
        times: Times = .usual,
        log: SessionLog
    ) async -> Int32 {
        let (happenings, happened) = AsyncStream.makeStream(of: Happening.self)

        let server = SessionServer(session: session, log: log) { event in
            happened.yield(.told(event))
        }

        // Hands on what the session tells, for as long as the session lives. It is
        // never cancelled: that would end the session's outputs.
        Task {
            await server.run()
        }

        let watching = [
            Task {
                for await _ in listener.readable {
                    happened.yield(.connectionWaits)
                }
            },
            Task {
                for await number in signals {
                    happened.yield(.signalled(number))
                }
            },
            after(times.firstWindow, tell: .firstWindowTimeRanOut, to: happened),
        ]

        defer {
            for task in watching {
                task.cancel()
            }
        }

        var lifetime = SessionLifetime()

        let ending = await serveUntilDone(
            happenings,
            telling: happened,
            listener: listener,
            server: server,
            lifetime: &lifetime,
            times: times,
            log: log
        )

        return await end(
            ending,
            happenings: happenings,
            telling: happened,
            listener: listener,
            server: server,
            session: session,
            lifetime: lifetime,
            times: times,
            log: log
        )
    }

    /// Takes what happens to the session, one thing at a time, until it is done.
    private static func serveUntilDone(
        _ happenings: AsyncStream<Happening>,
        telling happened: AsyncStream<Happening>.Continuation,
        listener: SessionListener,
        server: SessionServer,
        lifetime: inout SessionLifetime,
        times: Times,
        log: SessionLog
    ) async -> Ending {
        // The looks at the socket, while the session has no window.
        var checking: Task<Void, Never>?

        defer {
            checking?.cancel()
        }

        for await happening in happenings {
            var step = SessionLifetime.Step.goOn

            switch happening {
            case .connectionWaits:
                await serveWaitingConnections(of: listener, with: server, log: log)

            case .told(let event):
                step = lifetime.take(event)

                // A window is there, and finds the socket missing itself.
                if event == .windowConnected {
                    checking?.cancel()
                    checking = nil
                }

            case .signalled(SIGTERM):
                return .terminated

            case .signalled(SIGUSR1), .socketCheckDue:
                await restoreSocketIfLost(of: listener, with: server)

            case .firstWindowTimeRanOut:
                step = lifetime.firstWindowTimeRanOut()

            case .signalled, .shellTimeRanOut:
                break
            }

            switch step {
            case .goOn:
                break

            case .goOnWithoutAWindow:
                log.notice("No window is connected: the shell runs on")

                await restoreSocketIfLost(of: listener, with: server)

                checking?.cancel()
                checking = every(times.socketCheck, tolerance: times.socketCheckTolerance, tell: .socketCheckDue, to: happened)

            case .end(let end):
                return .done(end)
            }
        }

        return .nothingMoreHappens
    }

    /// Accepts the connections that wait, and serves each in a task of its own, so
    /// that the next one can take the place of the one before.
    private static func serveWaitingConnections(
        of listener: SessionListener,
        with server: SessionServer,
        log: SessionLog
    ) async {
        // Accepted where the shell is started: see `SessionListener`.
        let accepted = await server.withoutForking {
            listener.acceptWaiting()
        }

        for descriptor in accepted {
            guard let transport = DescriptorTransport(socket: descriptor, log: log) else {
                continue
            }

            Task {
                await server.serve(transport)
            }
        }
    }

    /// Makes the socket again if its file is gone, where the shell is started: see
    /// `SessionListener`.
    private static func restoreSocketIfLost(of listener: SessionListener, with server: SessionServer) async {
        _ = await server.withoutForking {
            listener.restoreIfLost()
        }
    }

    /// Says to whoever started the session that it listens, or why it cannot, and
    /// lets go of the descriptor it says so on.
    private static func say(_ readiness: SessionReadiness, on descriptor: Int32?) {
        guard let descriptor else {
            return
        }

        let line = Array(readiness.line.utf8)

        // One short line into an empty pipe: it is written whole, or not at all
        // when whoever started the session is gone, which ends nothing here.
        _ = line.withUnsafeBytes { buffer in
            write(descriptor, buffer.baseAddress, buffer.count)
        }

        close(descriptor)
    }

    // MARK: Times

    /// Tells that something is due, once, after a while. Cancelling the task takes
    /// it back.
    static func after(
        _ time: Duration,
        tell happening: Happening,
        to happened: AsyncStream<Happening>.Continuation
    ) -> Task<Void, Never> {
        Task {
            do {
                try await Task.sleep(for: time)
            } catch {
                return
            }

            happened.yield(happening)
        }
    }

    /// Tells that something is due, again and again, until the task is cancelled.
    private static func every(
        _ time: Duration,
        tolerance: Duration,
        tell happening: Happening,
        to happened: AsyncStream<Happening>.Continuation
    ) -> Task<Void, Never> {
        Task {
            while true {
                do {
                    try await Task.sleep(for: time, tolerance: tolerance)
                } catch {
                    return
                }

                happened.yield(happening)
            }
        }
    }
}
