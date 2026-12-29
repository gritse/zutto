//
//  Platform+DarwinSpawning.swift
//  Zutto
//

#if canImport(Darwin)

import Darwin

// Starting a session's process on macOS, which can be told in one flag that the new
// program gets no descriptor but the ones it is handed.

nonisolated extension Platform {
    /// Starts a program as a session of its own that inherits nothing of this
    /// process's but one descriptor, with the null device on its standard three.
    ///
    /// - Parameters:
    ///   - executable: The program's path.
    ///   - arguments: Its command line, with its own name first.
    ///   - ready: The one descriptor the program gets beside the standard three.
    ///   - signalsAtDefault: The signals the program gets back as a new program has
    ///     them, whatever this one inherited. Any other stays as it is here.
    ///   - disclaimed: Whether the program is started as the process that answers
    ///     for itself to the system's privacy (`Platform+DarwinResponsibility.swift`).
    ///     Where the system cannot be asked for that, or refuses a start that asks
    ///     for it, the program is started all the same, without it, and what comes
    ///     back says so.
    static func spawnSession(
        _ executable: String,
        arguments: [String],
        keeping ready: Int32,
        signalsAtDefault: [Int32],
        disclaimed: Bool
    ) -> SessionStarter.Spawned {
        let spawned = spawn(executable, arguments: arguments, keeping: ready, signalsAtDefault: signalsAtDefault, disclaimed: disclaimed)

        guard disclaimed, case .failure = spawned else {
            return spawned
        }

        // The call for it is private to the system, which may refuse a start that
        // asks for it. A program that is not there fails this way a second time.
        return spawn(executable, arguments: arguments, keeping: ready, signalsAtDefault: signalsAtDefault, disclaimed: false)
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
    public static func spawnForOutput(_ executable: String, arguments: [String], environment: [String: String], input: Int32? = nil, output: Int32) -> pid_t? {
        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?
        let flags = POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF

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
    /// descriptor: nothing to do on macOS, where every program is started with
    /// `POSIX_SPAWN_CLOEXEC_DEFAULT` and inherits nothing it was not handed.
    public static func closeInherited(keeping kept: Int32?) {}

    /// Starts the program once.
    private static func spawn(
        _ executable: String,
        arguments: [String],
        keeping ready: Int32,
        signalsAtDefault: [Int32],
        disclaimed: Bool
    ) -> SessionStarter.Spawned {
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

        let disclaims = disclaimed && makeAnswerForItself(&attributes)

        let words: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) } + [nil]

        defer {
            for word in words {
                free(word)
            }
        }

        var pid: pid_t = 0
        let code = posix_spawn(&pid, executable, &actions, &attributes, words, environ)

        return code == 0 ? .success(pid, disclaimed: disclaims) : .failure(code)
    }
}

#endif
