//
//  SessionProcess+Serving.swift
//  Hangar
//

import Foundation

// Being a session: serving one window after another on a socket that listens, for as
// long as the session has a shell that runs or a window. How the process comes to
// listen is in `SessionProcess+Listening.swift`.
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
    /// Serves the windows that connect to a listener, one after another, until the
    /// session is done, and then comes to its end.
    ///
    /// - Parameters:
    ///   - signals: SIGTERM, which ends the session, and SIGUSR1, at which it looks
    ///     whether its socket's file is still there, as they arrive.
    ///   - times: How long the session waits for what decides its life.
    ///   - shell: The shell the session starts by itself, before `ready`, as a holder
    ///     of the catalog's does; `nil` for one a window starts. A window's `start`
    ///     is ignored then, as a second one always is.
    ///   - input: A line that shell is typed once it shows its first prompt, or `nil`.
    ///   - ready: Says that the session listens, once its shell was started.
    /// - Returns: The status to exit with.
    static func serve(
        listener: SessionListener,
        session: RelaySession,
        signals: AsyncStream<Int32>,
        times: SessionTimes = .usual,
        log: SessionLog,
        shell: ShellStart? = nil,
        typing input: String? = nil,
        ready: () -> Void = {}
    ) async -> Int32 {
        let (happenings, happened) = AsyncStream.makeStream(of: SessionHappening.self)

        // What the machine is, is read here, where the session is a process: its
        // shell is chosen on it when a window leaves that to the session.
        let server = SessionServer(session: session, host: .thisOne, log: log) { event in
            happened.yield(.told(event))
        }

        let serving = SessionServing(
            listener: listener,
            server: server,
            session: session,
            times: times,
            log: log,
            happenings: happenings,
            happened: happened
        )

        // Hands on what the session tells, for as long as the session lives. It is
        // never cancelled: that would end the session's outputs.
        Task {
            await server.run()
        }

        if let shell {
            await server.startShellOfItsOwn(shell, typing: input)
        }

        ready()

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
            serving.after(times.firstWindow, tell: .firstWindowTimeRanOut),
        ]

        defer {
            for task in watching {
                task.cancel()
            }
        }

        var lifetime = SessionLifetime()
        let ending = await serveUntilDone(serving, lifetime: &lifetime)

        return await end(ending, of: serving, lifetime: lifetime)
    }

    /// Takes what happens to the session, one thing at a time, until it is done.
    private static func serveUntilDone(_ serving: SessionServing, lifetime: inout SessionLifetime) async -> SessionEnding {
        // The looks at the socket, while the session has no window.
        var checking: Task<Void, Never>?

        defer {
            checking?.cancel()
        }

        for await happening in serving.happenings {
            var step = SessionLifetime.Step.goOn

            switch happening {
            case .connectionWaits:
                await serveWaitingConnections(of: serving)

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
                await serving.restoreSocketIfLost()

            case .firstWindowTimeRanOut:
                step = lifetime.firstWindowTimeRanOut()

            case .signalled, .shellTimeRanOut:
                break
            }

            switch step {
            case .goOn:
                break

            case .goOnWithoutAWindow:
                serving.log.notice("No window is connected: the shell runs on")

                await serving.restoreSocketIfLost()

                checking?.cancel()
                checking = serving.every(serving.times.socketCheck, tolerance: serving.times.socketCheckTolerance, tell: .socketCheckDue)

            case .end(let end):
                return .done(end)
            }
        }

        return .nothingMoreHappens
    }

    /// Accepts the connections that wait, and serves each in a task of its own, so
    /// that the next one can take the place of the one before.
    private static func serveWaitingConnections(of serving: SessionServing) async {
        for descriptor in await serving.acceptWaiting() {
            guard let transport = DescriptorTransport(socket: descriptor, log: serving.log) else {
                continue
            }

            Task {
                await serving.server.serve(transport)
            }
        }
    }
}
