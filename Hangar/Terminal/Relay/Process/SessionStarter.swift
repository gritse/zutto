//
//  SessionStarter.swift
//  Hangar
//

import Darwin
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
/// - **No descriptor of the caller's** (`POSIX_SPAWN_CLOEXEC_DEFAULT`): it gets the
///   null device on its standard three and the pipe it says `ready` on, and nothing
///   else. So nothing of the app's is held open by it, and the app's reading of this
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
nonisolated enum SessionStarter {
    /// How starting a session went: what the program exits with, and what it prints.
    struct Outcome: Equatable, Sendable {
        /// The exit status: 0 when the session listens, and otherwise one of the
        /// system's (`sysexits.h`), which says where it went wrong.
        let status: Int32

        /// What goes to standard output: the session's process id on a line, when
        /// it listens.
        let output: String

        /// What goes to standard error: a line that says what went wrong.
        let errors: String

        static func started(_ pid: pid_t) -> Outcome {
            Outcome(status: EXIT_SUCCESS, output: "\(pid)\n", errors: "")
        }

        static func failed(_ status: Int32, _ message: String) -> Outcome {
            Outcome(status: status, output: "", errors: "hangar-session: \(message)\n")
        }
    }

    /// How long a session has to say that it listens. It takes less than a tenth of
    /// a second.
    static let usualTimeout = Duration.seconds(5)

    /// What the session said on the pipe, or did not.
    private enum Said {
        case line(String)

        /// The pipe ended without a line: the session is gone.
        case nothing

        case nothingInTime
    }

    /// What arrives while the session's line is waited for.
    private enum Piece {
        case bytes([UInt8])
        case timeRanOut
    }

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
            return .failed(EX_OSERR, "no pipe could be made: \(String(cString: strerror(errno)))")
        }

        let spawned = spawn(executable, serving: socket, saying: writing)

        // The session alone holds the end it writes to: when it is gone, the pipe ends.
        close(writing)

        guard case .success(let pid) = spawned else {
            close(reading)

            return .failed(EX_OSERR, "the session could not be started: \(String(cString: strerror(spawned.code)))")
        }

        switch await firstLine(from: reading, within: timeout) {
        case .line(let line):
            switch SessionReadiness(line: line) {
            case .ready:
                return .started(pid)

            case .failed(let reason):
                return .failed(EX_UNAVAILABLE, reason)

            case nil:
                return .failed(EX_SOFTWARE, "the session ended before it listened")
            }

        case .nothing:
            return .failed(EX_SOFTWARE, "the session ended before it listened")

        case .nothingInTime:
            kill(pid, SIGKILL)

            return .failed(EX_TEMPFAIL, "the session did not listen in time")
        }
    }

    // MARK: The pipe

    /// The lowest number an end of the pipe gets.
    private static let lowestPipeEnd: Int32 = 3

    /// A pipe whose ends are closed when a program is started, and are not among the
    /// standard three.
    ///
    /// Whoever starts this program may have closed one of those, as `start >&-`
    /// does, and the system then hands out its number for an end of the pipe. The
    /// session is given the null device on each of the three, which would take the
    /// place of that end, and the session's process id is printed to descriptor 1,
    /// which would go into the pipe. So both ends are moved up.
    ///
    /// - Returns: `nil` when no pipe could be made, with the system's `errno`.
    private static func pipeAboveTheStandardThree() -> (reading: Int32, writing: Int32)? {
        var ends: [Int32] = [-1, -1]

        guard pipe(&ends) == 0 else {
            return nil
        }

        let reading = fcntl(ends[0], F_DUPFD_CLOEXEC, lowestPipeEnd)
        let writing = fcntl(ends[1], F_DUPFD_CLOEXEC, lowestPipeEnd)
        let code = errno

        close(ends[0])
        close(ends[1])

        guard reading >= 0, writing >= 0 else {
            if reading >= 0 {
                close(reading)
            }

            if writing >= 0 {
                close(writing)
            }

            errno = code

            return nil
        }

        return (reading, writing)
    }

    // MARK: Starting

    /// How starting the program went: its process id, or the system's error.
    private enum Spawned {
        case success(pid_t)
        case failure(Int32)

        var code: Int32 {
            switch self {
            case .success: 0
            case .failure(let code): code
            }
        }
    }

    /// The signals the session gets back as a new program has them, whatever this
    /// program inherited. The hangup is not among them: it stays ignored.
    private static let signalsAtDefault = [SIGINT, SIGQUIT, SIGTERM, SIGPIPE, SIGCHLD, SIGUSR1]

    /// Starts the program as a session of its own that inherits nothing but the
    /// descriptor it says `ready` on.
    private static func spawn(_ executable: String, serving socket: String, saying ready: Int32) -> Spawned {
        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?

        posix_spawn_file_actions_init(&actions)
        posix_spawnattr_init(&attributes)

        defer {
            posix_spawn_file_actions_destroy(&actions)
            posix_spawnattr_destroy(&attributes)
        }

        // Nothing of the caller's on the standard three: what the session side prints
        // goes nowhere, and what it says is in the system's log.
        posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_addopen(&actions, STDOUT_FILENO, "/dev/null", O_WRONLY, 0)
        posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0)
        posix_spawn_file_actions_addinherit_np(&actions, ready)

        let flags = POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF
        var blocked = sigset_t()
        var atDefault = sigset_t()

        sigemptyset(&blocked)
        sigemptyset(&atDefault)

        for number in signalsAtDefault {
            sigaddset(&atDefault, number)
        }

        posix_spawnattr_setflags(&attributes, Int16(flags))
        posix_spawnattr_setsigmask(&attributes, &blocked)
        posix_spawnattr_setsigdefault(&attributes, &atDefault)

        let words = [executable, "serve", socket, SessionCommand.readyOption, String(ready)]
        let arguments: [UnsafeMutablePointer<CChar>?] = words.map { strdup($0) } + [nil]

        defer {
            for argument in arguments {
                free(argument)
            }
        }

        var pid: pid_t = 0
        let code = posix_spawn(&pid, executable, &actions, &attributes, arguments, environ)

        return code == 0 ? .success(pid) : .failure(code)
    }

    // MARK: Waiting for the session's line

    /// Reads the first line the session writes on the pipe, or finds that it wrote
    /// none. Nothing waits on the descriptor: it does not block, and `FileHandle`
    /// says when there is something to read. The descriptor is closed afterwards.
    private static func firstLine(from descriptor: Int32, within limit: Duration) async -> Said {
        let (pieces, feed) = AsyncStream.makeStream(of: Piece.self)
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)

        DescriptorFlags.setNonBlocking(descriptor)

        handle.readabilityHandler = { handle in
            var buffer = [UInt8](repeating: 0, count: 512)
            let count = read(descriptor, &buffer, buffer.count)

            if count > 0 {
                feed.yield(.bytes(Array(buffer[..<count])))

                return
            }

            if count < 0, errno == EAGAIN || errno == EINTR {
                return
            }

            // The end, or a pipe that cannot be read: nothing more comes.
            handle.readabilityHandler = nil
            feed.finish()
        }

        let timer = Task {
            do {
                try await Task.sleep(for: limit)
            } catch {
                return
            }

            feed.yield(.timeRanOut)
        }

        defer {
            timer.cancel()
            handle.readabilityHandler = nil
        }

        var line: [UInt8] = []

        for await piece in pieces {
            guard case .bytes(let bytes) = piece else {
                return .nothingInTime
            }

            line += bytes

            if let end = line.firstIndex(of: UInt8(ascii: "\n")) {
                return .line(String(decoding: line[..<end], as: UTF8.self))
            }
        }

        return .nothing
    }
}
