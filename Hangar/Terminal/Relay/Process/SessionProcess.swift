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
/// outlive its window (issue 57). How it serves, and how it comes to its end, is in
/// `SessionProcess+Serving.swift`.
///
/// What it exits with: 0 when the connection ended, `EX_USAGE` when it was started the
/// wrong way, `EX_OSERR` when its descriptors could not be set up, and 128 plus the
/// signal's number when a signal ended it. What a window sent that could not be read
/// is no exit status: it is logged, and the window is told in the protocol's `CLOSE`.
///
/// `run` and `serve` are `async` and belong to no actor, so they run where they are
/// called from: in the program that is its main actor. Nothing in them waits on
/// anything but tasks, and the work is done in the server's actor and the relay's, so
/// it does no harm there.
nonisolated enum SessionProcess {
    static let usage = "usage: hangar-session stdio\n"

    /// Runs the program.
    ///
    /// It changes the whole process it is called in: it ignores SIGPIPE, SIGTERM and
    /// SIGHUP, points standard output at standard error and standard input at nothing,
    /// and reads the protocol from what was there. So with `stdio` it is for
    /// `hangar-session` alone. The app and the tests never call it that way: a test
    /// serves over descriptors of its own, with `serve`.
    ///
    /// - Parameters:
    ///   - arguments: The command line, with the program's own name first.
    ///   - log: Takes what happens: reasons and numbers, never what was typed or
    ///     printed, nor the environment.
    /// - Returns: The status to exit with.
    static func run(arguments: [String], log: SessionLog) async -> Int32 {
        guard arguments.dropFirst().elementsEqual(["stdio"]), !hasTerminalOnItsStreams else {
            // The throwing write: the older one raises an exception when standard
            // error is closed, and takes the program down with it.
            try? FileHandle.standardError.write(contentsOf: Data(usage.utf8))

            return EX_USAGE
        }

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

    /// Whether the program was started by hand, with a terminal where the protocol is
    /// to travel. Frames must never be read from a terminal, nor written to one: the
    /// program then says how it is started, and does nothing.
    private static var hasTerminalOnItsStreams: Bool {
        isatty(STDIN_FILENO) != 0 || isatty(STDOUT_FILENO) != 0
    }
}
