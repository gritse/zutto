//
//  SessionProcess+Ending.swift
//  Hangar
//

import Foundation

// How a session comes to its end, once it is done or was told to end.
//
// Whichever it is, the socket goes first, so that no window arrives at a session on
// its way out. What the session said last to a window, the reason it ended the
// connection for, is given a while to leave. A session that was told to end, with
// SIGTERM, also ends its shell, and stays until that is gone: what kills a shell that
// ignores the hangup runs in this process (`ShellPty`).
//
// SIGTERM is what macOS sends every process an app left behind when the person stops
// the app's background activity, or force quits the app. It means "end the session",
// shell included.

extension SessionProcess {
    /// Comes to the end.
    ///
    /// - Parameter lifetime: What the session knew of its shell and its window when
    ///   it was done.
    /// - Returns: The status to exit with.
    static func end(_ ending: SessionEnding, of serving: SessionServing, lifetime: SessionLifetime) async -> Int32 {
        serving.listener.close()

        switch ending {
        case .done(let end):
            serving.log.notice(words(for: end))

            await serving.server.endWatchers(telling: nil)
            await drain(serving)

            return EXIT_SUCCESS

        case .nothingMoreHappens:
            return EXIT_SUCCESS

        case .terminated:
            serving.log.notice("Signal \(SIGTERM) arrived: the session ends, and its shell with it")

            await serving.server.endConnection(.sessionTerminated)
            await serving.server.endWatchers(telling: .sessionTerminated)
            serving.session.terminate()

            await drain(serving)

            if lifetime.shell == .running {
                await waitForShell(of: serving)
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
    private static func drain(_ serving: SessionServing) async {
        let hasLeft = await TimeLimit.finishes(within: serving.times.drain) { [server = serving.server] in
            await server.drained()
        }

        if !hasLeft {
            serving.log.error("What was sent to the window last did not leave in time, and is given up")
        }
    }

    /// Waits for the server to tell that the shell is gone, and gives up after a
    /// while.
    private static func waitForShell(of serving: SessionServing) async {
        let givingUp = serving.after(serving.times.shell, tell: .shellTimeRanOut)

        defer {
            givingUp.cancel()
        }

        for await happening in serving.happenings {
            switch happening {
            case .told(.shellEnded):
                return

            case .shellTimeRanOut:
                serving.log.error("The shell did not end in time, and is left behind")

                return

            default:
                continue
            }
        }
    }
}
