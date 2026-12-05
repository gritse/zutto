//
//  SessionStarter.swift
//  Hangar
//

import Foundation

/// What `hangar-session start` does: it starts a second copy of the program that
/// becomes the session, cut loose from whoever asked, and waits until that session
/// listens on its socket.
///
/// ```
/// app ── Process ──► hangar-session start ── posix_spawn ──► hangar-session serve
///                          │ exits once it read "ready"            │ stays
///                          └──────────── pipe ◄────────────────────┘
/// ```
///
/// What cuts the session loose:
///
/// - **A session of its own** (`POSIX_SPAWN_SETSID`): no terminal controls it, and its
///   process group is its own.
/// - **No descriptor of the caller's** (`POSIX_SPAWN_CLOEXEC_DEFAULT` on macOS, and on
///   Linux every descriptor marked before the start): it gets the null device on its
///   standard three and the pipe it says `ready` on, and nothing else. So nothing of the app's is held open by it, and the app's reading of this
///   program's output ends when this program does.
/// - **Signals as a new program has them**, but for the hangup, which is ignored
///   before the session exists and stays so: the session never has a moment in which
///   one would end it. The shell does not inherit that: SwiftTerm resets every signal
///   before it starts the shell (`Pty.swift` 113–131 at `6d86d9f`).
///
/// None of this decides whether macOS lets the session outlive the app
/// (`docs/server-research.md`, section 12.7). It is started with `posix_spawn`, never
/// with `fork`: a Swift program has threads, and a forked copy of one has only the
/// thread that forked.
///
/// The session is not waited for. Once this program has exited, the session is
/// nobody's child.
///
/// How the session's process is started is in `SessionStarter+Spawning.swift`, and
/// how its line is waited for in `SessionStarter+Waiting.swift`.
nonisolated enum SessionStarter {
    /// How starting a session went: what the program exits with, and what it prints.
    struct Outcome: Equatable, Sendable {
        /// The exit status: 0 when the session listens, and otherwise the one that
        /// says where it went wrong (`SessionExitStatus`).
        let status: Int32

        /// What goes to standard output: the session's process id on a line, when
        /// it listens.
        let output: String

        /// What goes to standard error: a line that says what went wrong.
        let errors: String

        static func started(_ pid: pid_t) -> Outcome {
            Outcome(status: SessionExitStatus.done, output: "\(pid)\n", errors: "")
        }

        static func failed(_ status: Int32, _ message: String) -> Outcome {
            Outcome(status: status, output: "", errors: "hangar-session: \(message)\n")
        }
    }

    /// How long a session has to say that it listens. It takes less than a tenth of
    /// a second.
    static let usualTimeout = Duration.seconds(5)

    /// Starts a session that listens on the socket.
    ///
    /// It changes the process it is called in: the hangup is ignored from here on.
    /// So it is for `hangar-session` alone.
    ///
    /// - Parameters:
    ///   - socket: The absolute path of the session's socket.
    ///   - executable: The program to start as the session: this program's own path.
    ///   - timeout: How long the session has to say that it listens.
    static func start(socket: String, executable: String, timeout: Duration = usualTimeout) async -> Outcome {
        // Inherited by the session as it is, also through its start.
        signal(SIGHUP, SIG_IGN)

        guard let (reading, writing) = pipeAboveTheStandardThree() else {
            return .failed(SessionExitStatus.systemFailure, "no pipe could be made: \(String(cString: strerror(errno)))")
        }

        let spawned = spawn(executable, serving: socket, saying: writing)

        // The session alone holds the end it writes to: when it is gone, the pipe ends.
        close(writing)

        guard case .success(let pid) = spawned else {
            close(reading)

            return .failed(SessionExitStatus.systemFailure, "the session could not be started: \(String(cString: strerror(spawned.code)))")
        }

        switch await firstLine(from: reading, within: timeout) {
        case .line(let line):
            switch SessionReadiness(line: line) {
            case .ready:
                return .started(pid)

            case .listensAlready:
                return .failed(SessionExitStatus.listensAlready, SessionSocketError.inUse.message)

            case .failed(let reason):
                return .failed(SessionExitStatus.noSession, reason)

            case nil:
                return .failed(SessionExitStatus.endedEarly, "the session ended before it listened")
            }

        case .nothing:
            return .failed(SessionExitStatus.endedEarly, "the session ended before it listened")

        case .nothingInTime:
            kill(pid, SIGKILL)

            return .failed(SessionExitStatus.noAnswer, "the session did not listen in time")
        }
    }
}
