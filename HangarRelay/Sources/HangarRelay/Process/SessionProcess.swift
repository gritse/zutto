//
//  SessionProcess.swift
//  Hangar
//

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
/// socket (`SessionProcess+Bridging.swift`), and `end` tells the session behind a
/// socket to end (`SessionProcess+EndCommand.swift`).
///
/// What it exits with is in `SessionExitStatus`: the app on another machine goes by
/// those numbers, so they keep their meaning from one version to the next.
///
/// What a window sent that could not be read is no exit status: it is logged, and the
/// window is told in the protocol's `CLOSE`.
///
/// `run` and what it calls are `async` and belong to no actor, so they run where they
/// are called from: in the program that is its main actor. Nothing in them waits on
/// anything but tasks, and the work is done in the server's actor and the relay's, so
/// it does no harm there.
public nonisolated enum SessionProcess {
    /// Runs the program.
    ///
    /// It changes the whole process it is called in: it ignores signals, changes the
    /// folder it is in, and with `connect` takes the protocol off the standard
    /// descriptors. So with a command it is for `hangar-session` alone. The
    /// app and the tests never call it that way: a test serves over a listener of
    /// its own, with `serve(listener:session:signals:times:log:)`.
    ///
    /// - Parameters:
    ///   - arguments: The command line, with the program's own name first.
    ///   - executable: Where this program is, which `start` starts a second copy of.
    ///   - log: Takes what happens: reasons and numbers, never what was typed or
    ///     printed, nor the environment.
    /// - Returns: The status to exit with.
    public static func run(arguments: [String], executable: String?, log: SessionLog) async -> Int32 {
        guard let command = SessionCommand(arguments: arguments) else {
            say(SessionCommand.usage)

            return SessionExitStatus.usage
        }

        do throws(SessionSocketError) {
            _ = try SessionSocket.address(for: command.socket)
        } catch {
            say("hangar-session: \(error.message)\n")

            return SessionExitStatus.usage
        }

        switch command {
        case .start(let socket):
            return await start(socket: socket, executable: executable)

        case .serve(let socket, let readyDescriptor):
            return await serve(socket: socket, readyDescriptor: readyDescriptor, log: log)

        case .connect(let socket):
            guard !hasTerminalOnItsStreams else {
                say(SessionCommand.usage)

                return SessionExitStatus.usage
            }

            return await connect(to: socket, log: log)

        case .end(let socket):
            return end(socket: socket)
        }
    }

    /// Starts a session, and prints what came of it.
    private static func start(socket: String, executable: String?) async -> Int32 {
        guard let executable else {
            say("hangar-session: the program does not know where it is\n")

            return SessionExitStatus.endedEarly
        }

        let outcome = await SessionStarter.start(socket: socket, executable: executable)

        answer(outcome.output)
        say(outcome.errors)

        return outcome.status
    }

    /// Says what whoever started the program asked for, on standard output: the
    /// process id of a session, on a line.
    static func answer(_ text: String) {
        guard !text.isEmpty else {
            return
        }

        try? FileHandle.standardOutput.write(contentsOf: Data(text.utf8))
    }

    /// Says something to whoever started the program, on standard error.
    public static func say(_ text: String) {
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
