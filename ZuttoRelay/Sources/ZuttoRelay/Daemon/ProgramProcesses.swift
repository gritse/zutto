//
//  ProgramProcesses.swift
//  Zutto
//

import Foundation

/// What the system says of the processes of this user: which run a program as a
/// session, and whether any runs a program from inside a folder.
///
/// The daemon says how many sessions it holds by the processes that run its program
/// as a session: those it started, and those a daemon of the same copy started before
/// it, which run on as nobody's children. The app removes a copy of Zutto Agent only
/// once no process runs from it.
///
/// A path is compared with its links followed, on both sides (`resolved`): the system
/// says where a process's program is as the file is, `/private/var/…`, where whoever
/// asks may know it as `/var/…`.
public nonisolated enum ProgramProcesses {
    /// The processes, but this one, that run a program as a session: its program,
    /// with nothing but the words of a session (`SessionProgram.sessionWords`) after
    /// it. What the program is started as otherwise, its daemon among it, is no
    /// session.
    public static func sessions(of program: SessionProgram) -> [pid_t] {
        let executable = resolved(program.executable)
        let words = program.sessionWords

        return (all() ?? []).filter { pid in
            pid != getpid()
                && self.executable(of: pid).map(resolved) == executable
                && arguments(of: pid)?.dropFirst().starts(with: words) == true
        }
    }

    /// Whether a process of this user runs a program as a daemon (`DaemonProgram.daemonWord`
    /// after it), the program's links followed on both sides.
    public static func isDaemonRunning(_ program: String) -> Bool {
        let wanted = resolved(program)

        for pid in all() ?? [] where pid != getpid() {
            guard let executable = executable(of: pid), resolved(executable) == wanted else {
                continue
            }

            if let arguments = arguments(of: pid), arguments.dropFirst().first == DaemonProgram.daemonWord {
                return true
            }
        }

        return false
    }

    /// Whether a process runs a program that is inside a folder.
    ///
    /// - Parameter folder: The folder's absolute path.
    public static func isAnyRunning(inside folder: String) -> Bool {
        let resolvedFolder = resolved(folder)
        let inside = resolvedFolder.hasSuffix("/") ? resolvedFolder : resolvedFolder + "/"

        // A system that cannot say counts as one where something runs.
        guard let pids = all() else {
            return true
        }

        return pids.contains { pid in
            executable(of: pid).map(resolved)?.hasPrefix(inside) == true
        }
    }

    /// A path with every link on the way followed, as the system has the file
    /// (`realpath(3)`), or the path as it is when that cannot be found: nothing is
    /// there.
    public static func resolved(_ path: String) -> String {
        guard let real = realpath(path, nil) else {
            return path
        }

        defer {
            free(real)
        }

        return String(cString: real)
    }

    /// The path of the program a process runs, or `nil` when it cannot be read.
    public static func executable(of pid: pid_t) -> String? {
        Platform.executable(of: pid)
    }

    /// What a process was started with, its program's name first, or `nil` when
    /// the system does not say: the process is gone, or not this user's.
    public static func arguments(of pid: pid_t) -> [String]? {
        Platform.arguments(of: pid)
    }

    /// Every process of the system, or `nil` when the system cannot say.
    static func all() -> [pid_t]? {
        Platform.processes()
    }
}
