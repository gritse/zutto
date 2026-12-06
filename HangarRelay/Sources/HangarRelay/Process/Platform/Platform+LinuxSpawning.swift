//
//  Platform+LinuxSpawning.swift
//  Hangar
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
// changes this process for good, which does no harm: it is `hangar-session start`,
// which starts nothing else and exits.

nonisolated extension Platform {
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
    ///   - answeringForItself: Not read: Linux has no process that answers for
    ///     another to a privacy of the system's.
    static func spawnSession(
        _ executable: String,
        arguments: [String],
        keeping ready: Int32,
        signalsAtDefault: [Int32],
        answeringForItself: Bool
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

        return code == 0 ? .success(pid, answersForItself: false) : .failure(code)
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

    /// Whether a session can be started as the process that answers for itself to
    /// the system's privacy. Never on Linux, which has no such thing.
    public static let makesSessionsAnswerForThemselves = false
}

#endif
