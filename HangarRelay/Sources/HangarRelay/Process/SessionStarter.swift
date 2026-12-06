//
//  SessionStarter.swift
//  Hangar
//

import Foundation

/// What `start` does: it starts a second copy of the session program that becomes the
/// session, cut loose from whoever asked, and waits until that session listens on its
/// socket. `hangar-session start` does it and exits. On a Mac the app's daemon does it
/// for each tab, and stays (`SessionProgram`).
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
/// - **Answering for itself**, on macOS, for a program that is asked to
///   (`SessionProgram.answersForItself`): the session is then the process the
///   system's privacy goes by for everything that runs in it, whoever started it and
///   whatever becomes of them.
///
/// Whether macOS lets the session outlive the app is decided by who starts it
/// (`docs/server-research.md`, sections 12.7 and 12.10). It is started with
/// `posix_spawn`, never with `fork`: a Swift program has threads, and a forked copy
/// of one has only the thread that forked.
///
/// The session is not waited for. Once `hangar-session start` has exited, the session
/// is nobody's child. A daemon that stays is its parent and never asks about its end.
///
/// How the session's process is started is in `SessionStarter+Spawning.swift`, and
/// how its line is waited for in `SessionStarter+Waiting.swift`.
public nonisolated enum SessionStarter {
    /// How starting a session went.
    public struct Outcome: Equatable, Sendable {
        /// The exit status: 0 when the session listens, and otherwise the one that
        /// says where it went wrong (`SessionExitStatus`).
        public let status: Int32

        /// The session's process, when it listens.
        public let pid: pid_t?

        /// What went wrong, in words, and nothing when the session listens.
        public let message: String

        /// Whether the session was started as the process that answers for itself
        /// to the system's privacy. Always `false` for a program that does not ask
        /// for it, and on a system that has no such thing or refused it.
        public let answersForItself: Bool

        /// What goes to standard output: the session's process id on a line, when
        /// it listens.
        var output: String {
            pid.map { "\($0)\n" } ?? ""
        }

        /// What goes to standard error: a line that says what went wrong, with the
        /// name of the program that says it.
        func errors(saidBy name: String) -> String {
            message.isEmpty ? "" : "\(name): \(message)\n"
        }

        static func started(_ pid: pid_t, answersForItself: Bool = false) -> Outcome {
            Outcome(status: SessionExitStatus.done, pid: pid, message: "", answersForItself: answersForItself)
        }

        static func failed(_ status: Int32, _ message: String) -> Outcome {
            Outcome(status: status, pid: nil, message: message, answersForItself: false)
        }
    }

    /// How long a session has to say that it listens. It takes less than a tenth of
    /// a second.
    public static let usualTimeout = Duration.seconds(5)

    /// Starts a session that listens on the socket.
    ///
    /// It changes the process it is called in: the hangup is ignored from here on.
    /// So it is for a session program and the app's daemon, never for the app with
    /// its window.
    ///
    /// - Parameters:
    ///   - socket: The absolute path of the session's socket.
    ///   - program: The program to start as the session.
    ///   - timeout: How long the session has to say that it listens.
    public static func start(socket: String, program: SessionProgram, timeout: Duration = usualTimeout) async -> Outcome {
        // Inherited by the session as it is, also through its start.
        signal(SIGHUP, SIG_IGN)

        guard let (reading, writing) = pipeAboveTheStandardThree() else {
            return .failed(SessionExitStatus.systemFailure, "no pipe could be made: \(String(cString: strerror(errno)))")
        }

        let spawned = spawn(program, serving: socket, saying: writing)

        // The session alone holds the end it writes to: when it is gone, the pipe ends.
        close(writing)

        guard case .success(let pid, let answersForItself) = spawned else {
            close(reading)

            return .failed(SessionExitStatus.systemFailure, "the session could not be started: \(String(cString: strerror(spawned.code)))")
        }

        switch await firstLine(from: reading, within: timeout) {
        case .line(let line):
            switch SessionReadiness(line: line) {
            case .ready:
                return .started(pid, answersForItself: answersForItself)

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
