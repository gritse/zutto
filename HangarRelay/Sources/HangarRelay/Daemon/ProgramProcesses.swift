//
//  ProgramProcesses.swift
//  Hangar
//

import Darwin

/// What the system says of the processes of this user: which run a program as a
/// session, and whether any runs a program from inside a folder.
///
/// The daemon says how many sessions it holds by the processes that run its program
/// as a session: those it started, and those a daemon of the same copy started before
/// it, which run on as nobody's children. The app removes a copy of Hangar Agent only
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
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)

        guard pid > 0, proc_pidpath(pid, &path, UInt32(path.count)) > 0 else {
            return nil
        }

        return String(cString: path)
    }

    /// What a process was started with, its program's name first, or `nil` when
    /// the system does not say: the process is gone, or not this user's.
    public static func arguments(of pid: pid_t) -> [String]? {
        var size = maximumArguments()
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var buffer = [UInt8](repeating: 0, count: size)

        guard pid > 0, size > 0, sysctl(&mib, 3, &buffer, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else {
            return nil
        }

        // How many arguments there are, the program's path, the padding after it,
        // and then the arguments, each ended by a zero.
        let count = buffer.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        var index = MemoryLayout<Int32>.size

        while index < size, buffer[index] != 0 {
            index += 1
        }

        while index < size, buffer[index] == 0 {
            index += 1
        }

        var arguments: [String] = []

        while arguments.count < count, index < size {
            let start = index

            while index < size, buffer[index] != 0 {
                index += 1
            }

            arguments.append(String(decoding: buffer[start..<index], as: UTF8.self))
            index += 1
        }

        return arguments
    }

    /// The most a process's arguments and environment take up.
    private static func maximumArguments() -> Int {
        var mib: [Int32] = [CTL_KERN, KERN_ARGMAX]
        var maximum: Int32 = 0
        var size = MemoryLayout<Int32>.size

        guard sysctl(&mib, 2, &maximum, &size, nil, 0) == 0 else {
            return 0
        }

        return Int(maximum)
    }

    /// Every process of the system, or `nil` when the system cannot say: the list
    /// could not be read, or filled all the room it was given.
    static func all() -> [pid_t]? {
        list { buffer, size in
            proc_listpids(UInt32(PROC_ALL_PIDS), 0, buffer, size)
        }
    }

    /// Asks the system for a list of processes, with room for more than it had a
    /// moment before, or `nil` when it cannot be read or may not be whole.
    private static func list(_ ask: (UnsafeMutableRawPointer?, Int32) -> Int32) -> [pid_t]? {
        let needed = ask(nil, 0)

        guard needed > 0 else {
            return nil
        }

        var pids = [pid_t](repeating: 0, count: Int(needed) / MemoryLayout<pid_t>.size + 64)
        let size = Int32(pids.count * MemoryLayout<pid_t>.size)
        let filled = pids.withUnsafeMutableBytes { ask($0.baseAddress, size) }

        guard filled > 0, filled < size else {
            return nil
        }

        return pids.prefix(Int(filled) / MemoryLayout<pid_t>.size).filter { $0 > 0 }
    }
}
