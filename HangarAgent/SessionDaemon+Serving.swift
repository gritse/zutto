//
//  SessionDaemon+Serving.swift
//  Hangar Agent
//

import Darwin
import HangarRelay

// Being the daemon: answering whoever connects to its socket, one line each way, for
// as long as it is not told to end or to start again.
//
// Everything that happens to it arrives in one stream and is taken one at a time: a
// connection waits, a signal arrives, a connection asked for a restart, a look at the
// socket is due. Each connection is answered in a task of its own
// (`SessionDaemon+Answering.swift`), so that a session that is slow to listen holds up
// nobody else's.
//
// A test calls `serve` in its own process, with a listener in a folder of its own,
// signals it feeds, and a `start` that starts nothing.

extension SessionDaemon {
    /// What happens to the daemon.
    private enum Happening: Sendable {
        case connectionWaits
        case signalled(Int32)
        case restartAsked
        case socketLookDue
    }

    /// How long whoever connected has to send its line.
    nonisolated static let usualRequestTime = Duration.seconds(5)

    /// How often the daemon looks whether its socket's file is still there. A tool
    /// that cleans temporary folders, or the person, can delete it: the daemon
    /// would run on and be found by nobody. It stays for weeks, so it looks by
    /// itself, as a session without a window does, and makes the socket again.
    nonisolated static let usualSocketLook = Duration.seconds(60)

    /// Serves whoever connects to a listener until the daemon is told to end or to
    /// start again, and then stops listening.
    ///
    /// - Parameters:
    ///   - signals: SIGTERM, which ends the daemon, and SIGUSR1, at which it looks
    ///     whether its socket's file is still there, as they arrive.
    ///   - hello: What it answers to `hello`.
    ///   - requestTime: How long whoever connected has to send its line.
    ///   - socketLook: How often it looks whether its socket's file is still there.
    ///   - start: Starts a session that listens on a socket, and says how it went.
    /// - Returns: The status to exit with.
    static func serve(
        listener: SessionListener,
        signals: AsyncStream<Int32>,
        hello: DaemonReply,
        requestTime: Duration = usualRequestTime,
        socketLook: Duration = usualSocketLook,
        log: SessionLog,
        start: @escaping (String) async -> SessionStarter.Outcome
    ) async -> Int32 {
        let (happenings, happened) = AsyncStream.makeStream(of: Happening.self)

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
            Task {
                // When exactly it looks does not matter: the system may put the
                // look together with whatever else wakes the Mac.
                while (try? await Task.sleep(for: socketLook, tolerance: socketLook / 6)) != nil {
                    happened.yield(.socketLookDue)
                }
            },
        ]

        defer {
            for task in watching {
                task.cancel()
            }
        }

        for await happening in happenings {
            switch happening {
            case .connectionWaits:
                for descriptor in listener.acceptWaiting() {
                    Task {
                        let asksRestart = await answer(descriptor, hello: hello, requestTime: requestTime, log: log, start: start)

                        if asksRestart {
                            happened.yield(.restartAsked)
                        }
                    }
                }

            case .signalled(SIGUSR1), .socketLookDue:
                listener.restoreIfLost()

            case .signalled(let number):
                log.notice("The daemon was told to end, by signal \(number). Its sessions run on")
                listener.close()

                return Status.terminated

            case .restartAsked:
                log.notice("The daemon was asked to start again, and exits. Its sessions run on")
                listener.close()

                return Status.restartAsked
            }
        }

        return Status.terminated
    }
}
