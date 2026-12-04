//
//  SessionStarter+Spawning.swift
//  Hangar
//

import Darwin

// Starting the session's process, cut loose from this one: the pipe it says that it
// listens on, and what `posix_spawn` is told.

extension SessionStarter {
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
    static func pipeAboveTheStandardThree() -> (reading: Int32, writing: Int32)? {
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

    /// How starting the program went: its process id, or the system's error.
    enum Spawned {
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
    static func spawn(_ executable: String, serving socket: String, saying ready: Int32) -> Spawned {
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
}
