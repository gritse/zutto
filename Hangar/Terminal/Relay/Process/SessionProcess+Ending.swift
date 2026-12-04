//
//  SessionProcess+Ending.swift
//  Hangar
//

import Darwin

// How a session comes to its end, once it is done or was told to end.
//
// Whichever it is, the socket goes first, so that no window arrives at a session on
// its way out. What the session said last to a window, the reason it ended the
// connection for, is given a while to leave. A session that was told to end, with
// SIGTERM, also ends its shell, and stays until that is gone: what kills a shell that
// ignores the hangup runs in this process (`ShellPty`).
//
// SIGTERM is what macOS sends every process an app left behind when the person stops
// the app's background activity, or force quits the app (`docs/server-research.md`,
// section 12.7). It means "end the session", shell included.

extension SessionProcess {
    /// Comes to the end.
    ///
    /// - Parameters:
    ///   - happenings: What happens to the session, which still says when the shell
    ///     is gone.
    ///   - lifetime: What the session knew of its shell and its window when it was
    ///     done.
    /// - Returns: The status to exit with.
    static func end(
        _ ending: Ending,
        happenings: AsyncStream<Happening>,
        telling happened: AsyncStream<Happening>.Continuation,
        listener: SessionListener,
        server: SessionServer,
        session: RelaySession,
        lifetime: SessionLifetime,
        times: Times,
        log: SessionLog
    ) async -> Int32 {
        listener.close()

        switch ending {
        case .done(let end):
            log.notice(words(for: end))

            await drain(server, within: times.drain, log: log)

            return EXIT_SUCCESS

        case .nothingMoreHappens:
            return EXIT_SUCCESS

        case .terminated:
            log.notice("Signal \(SIGTERM) arrived: the session ends, and its shell with it")

            await server.endConnection(.sessionTerminated)
            session.terminate()

            await drain(server, within: times.drain, log: log)

            if lifetime.shell == .running {
                await waitForShell(happenings, telling: happened, within: times.shell, log: log)
            }

            return 128 + SIGTERM
        }
    }

    /// Why a session is done, for its log.
    private static func words(for end: SessionLifetime.End) -> String {
        switch end {
        case .windowGoneWithoutAShell:
            "The window is gone, and no shell runs: the session ends"

        case .shellEndedWithoutAWindow:
            "The shell ended, and no window is connected: the session ends"

        case .nobodyCame:
            "No window came, and no shell was started: the session ends"
        }
    }

    /// Waits for what was sent last to leave, the reason a connection was ended for
    /// among it, and gives up after a while: a window that does not read holds
    /// nothing up.
    private static func drain(_ server: SessionServer, within limit: Duration, log: SessionLog) async {
        let (results, result) = AsyncStream.makeStream(of: Bool.self)

        // Not a group of tasks: a group waits for all of its tasks, and the one
        // that waits for a window that never reads would never end.
        Task {
            await server.drained()

            result.yield(true)
        }

        let givingUp = Task {
            do {
                try await Task.sleep(for: limit)
            } catch {
                return
            }

            result.yield(false)
        }

        for await hasLeft in results {
            if !hasLeft {
                log.error("What was sent to the window last did not leave in time, and is given up")
            }

            break
        }

        givingUp.cancel()
    }

    /// Waits for the server to tell that the shell is gone, and gives up after a
    /// while.
    private static func waitForShell(
        _ happenings: AsyncStream<Happening>,
        telling happened: AsyncStream<Happening>.Continuation,
        within limit: Duration,
        log: SessionLog
    ) async {
        let givingUp = after(limit, tell: .shellTimeRanOut, to: happened)

        defer {
            givingUp.cancel()
        }

        for await happening in happenings {
            switch happening {
            case .told(.shellEnded):
                return

            case .shellTimeRanOut:
                log.error("The shell did not end in time, and is left behind")

                return

            default:
                continue
            }
        }
    }
}
