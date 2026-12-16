//
//  SessionDaemon+Serving.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

// Being the daemon: answering whoever connects to its per-build socket, one line each
// way, and serving the catalog on the agent's socket when it keeps it, for as long
// as it is not told to end, or hands the catalog over to a newer agent.
//
// Everything that happens to it arrives in one stream and is taken one at a time: a
// connection waits on either socket, a signal arrives, a look at the sockets is due.
// Each connection is answered in a task of its own (`SessionDaemon+Answering.swift`,
// `CatalogConnection`), so that a session that is slow to listen holds up nobody
// else's.
//
// A test calls `serve` in its own process, with a listener in a folder of its own,
// signals it feeds, and work that starts nothing.

extension SessionDaemon {
    /// What happens to the daemon.
    private enum Happening: Sendable {
        case connectionWaits
        case catalogConnectionWaits
        case signalled(Int32)
        case socketLookDue
        case handedOver
    }

    /// How long whoever connected has to send its line.
    nonisolated static let usualRequestTime = Duration.seconds(5)

    /// How often the daemon looks whether its socket's file is still there. A tool
    /// that cleans temporary folders, or the person, can delete it: the daemon
    /// would run on and be found by nobody. It stays for weeks, so it looks by
    /// itself, as a session without a window does, and makes the socket again.
    nonisolated static let usualSocketLook = Duration.seconds(60)

    /// Serves whoever connects to a listener until the daemon is told to end, and
    /// then stops listening.
    ///
    /// - Parameters:
    ///   - signals: SIGTERM, which ends the daemon, and SIGUSR1, at which it looks
    ///     whether its socket's file is still there, and whether the catalog's
    ///     sessions and their holders agree, as they arrive.
    ///   - hello: What it answers to `hello`.
    ///   - requestTime: How long whoever connected has to send its line.
    ///   - socketLook: How often it looks whether its socket's file is still there,
    ///     and whether the catalog's sessions and their holders agree.
    ///   - work: What it does for whoever asks.
    ///   - catalog: The catalog it serves, or `nil` when it serves none.
    /// - Returns: The status to exit with.
    static func serve(
        listener: SessionListener,
        signals: AsyncStream<Int32>,
        hello: DaemonReply,
        requestTime: Duration = usualRequestTime,
        socketLook: Duration = usualSocketLook,
        log: SessionLog,
        work: DaemonWork,
        catalog: DaemonCatalog? = nil
    ) async -> Int32 {
        let (happenings, happened) = AsyncStream.makeStream(of: Happening.self)

        var watching = [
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

        if let catalog {
            watching.append(Task {
                for await _ in catalog.listener.readable {
                    happened.yield(.catalogConnectionWaits)
                }
            })
            watching.append(Task {
                for await _ in catalog.handedOver {
                    happened.yield(.handedOver)
                }
            })
        }

        defer {
            for task in watching {
                task.cancel()
            }
        }

        catalog?.look()

        for await happening in happenings {
            switch happening {
            case .connectionWaits:
                for descriptor in listener.acceptWaiting() {
                    Task {
                        await answer(descriptor, hello: hello, requestTime: requestTime, log: log, work: work)
                    }
                }

            case .catalogConnectionWaits:
                catalog?.acceptWaiting()

            case .signalled(SIGUSR1), .socketLookDue:
                listener.restoreIfLost()
                catalog?.look()

            case .signalled(let number):
                log.notice("The daemon was told to end, by signal \(number). Its sessions run on")
                listener.close()
                catalog?.close()

                return Status.terminated

            case .handedOver:
                log.notice("The daemon handed the catalog over, and ends. Its sessions run on")
                listener.close()
                await catalog?.drainLeaving()
                catalog?.close()

                return Status.handedOver
            }
        }

        return Status.terminated
    }
}
