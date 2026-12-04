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
/// A session process holds one tab's shell behind a Unix socket, and serves one window
/// after another over it. It is nobody's child, and outlives the app that had it
/// started: `start` starts it and returns (`SessionStarter`), and `serve` is the
/// session itself (`SessionProcess+Serving.swift`). When it is done is in
/// `SessionLifetime`, and how it comes to its end in `SessionProcess+Ending.swift`.
/// `connect` passes bytes between its standard input and output and a session's
/// socket (`SessionProcess+Bridging.swift`).
///
/// What it exits with:
///
/// | Status | When |
/// |---|---|
/// | 0 | `start`: the session listens. `serve`: the session was done. `connect`: the connection ended |
/// | 64 `EX_USAGE` | It was started the wrong way, or the socket's path is not absolute or too long |
/// | 69 `EX_UNAVAILABLE` | `start` and `serve`: the session could not listen. `connect`: no session listens there |
/// | 70 `EX_SOFTWARE` | `start`: the session ended before it said anything |
/// | 71 `EX_OSERR` | A pipe, a descriptor or the session's process could not be made |
/// | 75 `EX_TEMPFAIL` | `start`: the session did not listen in time |
/// | 143 | `serve`: SIGTERM ended the session, and its shell with it |
///
/// What a window sent that could not be read is no exit status: it is logged, and the
/// window is told in the protocol's `CLOSE`.
///
/// `run` and what it calls are `async` and belong to no actor, so they run where they
/// are called from: in the program that is its main actor. Nothing in them waits on
/// anything but tasks, and the work is done in the server's actor and the relay's, so
/// it does no harm there.
nonisolated enum SessionProcess {
    /// How long a session waits for what decides its life, unless a test says
    /// otherwise.
    struct Times: Sendable {
        /// How long a first window has to come before a session without a shell
        /// ends: whoever started it is gone.
        var firstWindow = Duration.seconds(30)

        /// How often a session without a window looks whether its socket's file is
        /// still there, and how late a look may come: several sessions can so be
        /// woken at once.
        var socketCheck = Duration.seconds(30)
        var socketCheckTolerance = Duration.seconds(10)

        /// How long what was sent to the window last has to leave before it is
        /// given up.
        var drain = Duration.seconds(5)

        /// How long the shell has to end: the three seconds it has after the hangup
        /// before it is killed, the five SwiftTerm then reads what it left, and a
        /// margin.
        var shell = Duration.seconds(10)

        static let usual = Times()
    }

    /// Runs the program.
    ///
    /// It changes the whole process it is called in: it ignores signals, changes the
    /// folder it is in, and with `connect` and `stdio` takes the protocol off the
    /// standard descriptors. So with a command it is for `hangar-session` alone. The
    /// app and the tests never call it that way: a test serves over a listener of
    /// its own, with `serve(listener:session:signals:times:log:)`.
    ///
    /// - Parameters:
    ///   - arguments: The command line, with the program's own name first.
    ///   - executable: Where this program is, which `start` starts a second copy of.
    ///   - log: Takes what happens: reasons and numbers, never what was typed or
    ///     printed, nor the environment.
    /// - Returns: The status to exit with.
    static func run(arguments: [String], executable: String?, log: SessionLog) async -> Int32 {
        guard let command = SessionCommand(arguments: arguments) else {
            say(SessionCommand.usage)

            return EX_USAGE
        }

        if let socket = command.socket {
            do throws(SessionSocketError) {
                _ = try SessionSocket.address(for: socket)
            } catch {
                say("hangar-session: \(error.message)\n")

                return EX_USAGE
            }
        }

        switch command {
        case .start(let socket):
            return await start(socket: socket, executable: executable)

        case .serve(let socket, let readyDescriptor):
            return await serve(socket: socket, readyDescriptor: readyDescriptor, log: log)

        case .connect(let socket):
            guard !hasTerminalOnItsStreams else {
                say(SessionCommand.usage)

                return EX_USAGE
            }

            return await connect(to: socket, log: log)

        case .stdio:
            guard !hasTerminalOnItsStreams else {
                say(SessionCommand.usage)

                return EX_USAGE
            }

            return await serveOverStandardStreams(log: log)
        }
    }

    /// Starts a session, and prints what came of it.
    private static func start(socket: String, executable: String?) async -> Int32 {
        guard let executable else {
            say("hangar-session: the program does not know where it is\n")

            return EX_SOFTWARE
        }

        let outcome = await SessionStarter.start(socket: socket, executable: executable)

        try? FileHandle.standardOutput.write(contentsOf: Data(outcome.output.utf8))
        say(outcome.errors)

        return outcome.status
    }

    /// Says something to whoever started the program, on standard error.
    static func say(_ text: String) {
        guard !text.isEmpty else {
            return
        }

        // The throwing write: the older one raises an exception when standard
        // error is closed, and takes the program down with it.
        try? FileHandle.standardError.write(contentsOf: Data(text.utf8))
    }

    /// Whether the program was started by hand, with a terminal where the protocol is
    /// to travel. Frames must never be read from a terminal, nor written to one: the
    /// program then says how it is started, and does nothing.
    private static var hasTerminalOnItsStreams: Bool {
        isatty(STDIN_FILENO) != 0 || isatty(STDOUT_FILENO) != 0
    }
}
