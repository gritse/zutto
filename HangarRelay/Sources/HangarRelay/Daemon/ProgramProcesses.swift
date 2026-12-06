//
//  ProgramProcesses.swift
//  Hangar
//

import Darwin

/// What the system says of the processes of this user: which are a process's
/// children, and whether any runs a program from inside a folder.
///
/// The daemon says how many sessions it holds by its children: it starts each
/// session as one, and nobody waits for them, so one that ended is gone from the
/// list. The app removes a copy of Hangar Agent only once no process runs from it.
public nonisolated enum ProgramProcesses {
    /// The processes whose parent is this one.
    public static func children(of parent: pid_t) -> [pid_t] {
        list { buffer, size in
            proc_listpids(UInt32(PROC_PPID_ONLY), UInt32(parent), buffer, size)
        }
    }

    /// Whether a process runs a program that is inside a folder.
    ///
    /// - Parameter folder: The folder's absolute path, with its links followed.
    public static func isAnyRunning(inside folder: String) -> Bool {
        let inside = folder.hasSuffix("/") ? folder : folder + "/"
        let all = list { buffer, size in
            proc_listpids(UInt32(PROC_ALL_PIDS), 0, buffer, size)
        }

        return all.contains { pid in
            executable(of: pid)?.hasPrefix(inside) == true
        }
    }

    /// The path of the program a process runs, or `nil` when it cannot be read.
    public static func executable(of pid: pid_t) -> String? {
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)

        guard pid > 0, proc_pidpath(pid, &path, UInt32(path.count)) > 0 else {
            return nil
        }

        return String(cString: path)
    }

    /// Asks the system for a list of processes, with room for more than it had a
    /// moment before.
    private static func list(_ ask: (UnsafeMutableRawPointer?, Int32) -> Int32) -> [pid_t] {
        let needed = ask(nil, 0)

        guard needed > 0 else {
            return []
        }

        var pids = [pid_t](repeating: 0, count: Int(needed) / MemoryLayout<pid_t>.size + 64)
        let size = Int32(pids.count * MemoryLayout<pid_t>.size)
        let filled = pids.withUnsafeMutableBytes { ask($0.baseAddress, size) }

        guard filled > 0 else {
            return []
        }

        return pids.prefix(Int(filled) / MemoryLayout<pid_t>.size).filter { $0 > 0 }
    }
}
