//
//  Platform+LinuxSpawning.swift
//  Zutto
//

#if os(Linux)

import Foundation

// Starting a session's process on Linux, which has no way to say in one flag that a
// new program gets no descriptor but the ones it is handed, and whose static C library
// has no call to close a range of them in the new process (`close_range`,
// `posix_spawn_file_actions_addclosefrom_np`).
//
// So this process marks every descriptor it holds as closed when a program is started,
// but for the one the session is handed, and then starts the session. It does so in
// itself and not in the new process, where the runtime's own descriptors are. That
// changes this process for good, which does no harm: `zutto-session start` starts
// nothing else and exits, and a daemon opens what it opens later closed on exec. A
// descriptor another of the daemon's threads opens meanwhile is closed by the session
// itself (`closeInherited`).

nonisolated extension Platform {
    /// Whether a session's program asks the system's privacy as an app, which a
    /// session is started to answer for itself to: no, a process on Linux answers
    /// to no app.
    public static let sessionsAnswerToAnApp = false

    /// The highest number a descriptor is taken to have when the system does not
    /// list them.
    private static let highestDescriptorTried: Int32 = 4096

    /// Starts a program as a session of its own that inherits nothing of this
    /// process's but one descriptor, with the null device on its standard three.
    ///
    /// - Parameters:
    ///   - executable: The program's path.
    ///   - arguments: Its command line, with its own name first.
    ///   - ready: The one descriptor the program gets beside the standard three.
    ///   - signalsAtDefault: The signals the program gets back as a new program has
    ///     them, whatever this one inherited. Any other stays as it is here.
    ///   - disclaimed: Not for Linux, whose processes answer to no app: a macOS
    ///     start asks for it (`Platform+DarwinSpawning.swift`).
    static func spawnSession(
        _ executable: String,
        arguments: [String],
        keeping ready: Int32,
        signalsAtDefault: [Int32],
        disclaimed: Bool
    ) -> SessionStarter.Spawned {
        for descriptor in descriptorsAboveTheStandardThree() where descriptor != ready {
            DescriptorFlags.setCloseOnExec(descriptor)
        }

        // The pipe's end was made to be closed too. The session gets it.
        _ = fcntl(ready, F_SETFD, 0)

        var actions = posix_spawn_file_actions_t()
        var attributes = posix_spawnattr_t()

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

        let flags = POSIX_SPAWN_SETSID | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF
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

        let words: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) } + [nil]

        defer {
            for word in words {
                free(word)
            }
        }

        var pid: pid_t = 0
        let code = posix_spawn(&pid, executable, &actions, &attributes, words, environ)

        return code == 0 ? .success(pid, disclaimed: false) : .failure(code)
    }

    /// Starts a short program for what it prints, in a process group of its own
    /// that it leads, so that what it starts can be ended with it: the null device
    /// on its standard error, and on its input unless it is handed one, a pipe's end
    /// on its output, the signals whoever started it may have changed back as a new
    /// program has them, and nothing else of this process's.
    ///
    /// - Parameters:
    ///   - executable: The program's path.
    ///   - arguments: Its arguments, without its own name, which is its path.
    ///   - environment: Its whole environment.
    ///   - input: The descriptor it reads from, or `nil` for the null device.
    ///   - output: The descriptor it prints to.
    /// - Returns: Its process, or `nil` when it could not be started.
    ///
    /// Every descriptor of this process is marked to be closed first, as for a
    /// session, the output too: the program gets it as its standard output, which
    /// is not marked, and not under its own number beside it.
    public static func spawnForOutput(_ executable: String, arguments: [String], environment: [String: String], input: Int32? = nil, output: Int32) -> pid_t? {
        for descriptor in descriptorsAboveTheStandardThree() {
            DescriptorFlags.setCloseOnExec(descriptor)
        }

        var actions = posix_spawn_file_actions_t()
        var attributes = posix_spawnattr_t()
        let flags = POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF

        posix_spawn_file_actions_init(&actions)
        posix_spawnattr_init(&attributes)

        defer {
            posix_spawn_file_actions_destroy(&actions)
            posix_spawnattr_destroy(&attributes)
        }

        if let input {
            posix_spawn_file_actions_adddup2(&actions, input, STDIN_FILENO)
        } else {
            posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
        }

        posix_spawn_file_actions_adddup2(&actions, output, STDOUT_FILENO)
        posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0)

        var blocked = sigset_t()
        var atDefault = sigset_t()

        sigemptyset(&blocked)
        sigemptyset(&atDefault)

        for number in [SIGCHLD, SIGPIPE, SIGHUP, SIGTERM, SIGUSR1, SIGINT, SIGQUIT] {
            sigaddset(&atDefault, number)
        }

        posix_spawnattr_setflags(&attributes, Int16(flags))
        posix_spawnattr_setpgroup(&attributes, 0)
        posix_spawnattr_setsigmask(&attributes, &blocked)
        posix_spawnattr_setsigdefault(&attributes, &atDefault)

        let words: [UnsafeMutablePointer<CChar>?] = ([executable] + arguments).map { strdup($0) } + [nil]
        let variables: [UnsafeMutablePointer<CChar>?] = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]

        defer {
            for word in words + variables {
                free(word)
            }
        }

        var pid: pid_t = 0

        return posix_spawn(&pid, executable, &actions, &attributes, words, variables) == 0 ? pid : nil
    }

    /// Closes what this process inherited beside the standard three, but one
    /// descriptor. A session started by a daemon calls it first: the daemon has
    /// threads, and what another of them opened while the session was being started
    /// may have been inherited, as the descriptors are marked before a start and not
    /// in the new process.
    ///
    /// Only a descriptor that is not closed on exec can have come through one: what
    /// this process opened itself by then, as the runtime's own, is closed on exec,
    /// and stays.
    public static func closeInherited(keeping kept: Int32?) {
        for descriptor in descriptorsAboveTheStandardThree() where descriptor != kept {
            let flags = fcntl(descriptor, F_GETFD)

            if flags >= 0, flags & FD_CLOEXEC == 0 {
                close(descriptor)
            }
        }
    }

    /// The descriptors this process holds beside the standard three, as the system
    /// lists them (`/proc/self/fd`), or every number one could have when it does not.
    private static func descriptorsAboveTheStandardThree() -> [Int32] {
        let lowest = STDERR_FILENO + 1

        guard let names = try? FileManager.default.contentsOfDirectory(atPath: "/proc/self/fd") else {
            var limit = rlimit()

            // A limit the system does not tell, or one below the standard three,
            // leaves the highest number tried, or none.
            guard getrlimit(RLIMIT_NOFILE, &limit) == 0 else {
                return Array(lowest..<highestDescriptorTried)
            }

            let end = Int32(clamping: min(limit.rlim_cur, rlim_t(highestDescriptorTried)))

            return Array(lowest..<max(lowest, end))
        }

        return names.compactMap { Int32($0) }.filter { $0 >= lowest }
    }
}

#endif
