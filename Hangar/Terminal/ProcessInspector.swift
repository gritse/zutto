//
//  ProcessInspector.swift
//  Hangar
//

import Darwin
import Foundation

/// Looks at what a shell is running, by asking the system about its processes.
nonisolated enum ProcessInspector {
    /// The name of a process the shell is running, or `nil` when the shell sits idle at its prompt.
    ///
    /// The program in the terminal's foreground comes first. Without one, a background
    /// job counts too, because it also ends when the terminal closes.
    ///
    /// - Parameters:
    ///   - shell: The process id of the shell.
    ///   - descriptor: The file descriptor of the shell's terminal.
    static func runningProcess(shell: pid_t, descriptor: Int32) -> String? {
        guard shell > 0 else {
            return nil
        }

        // At its prompt the shell itself is in the foreground. A program it runs
        // gets a process group of its own and takes the foreground from it.
        let foreground = tcgetpgrp(descriptor)

        if foreground > 0, foreground != shell {
            return name(of: foreground)
        }

        return firstChild(of: shell).map(name(of:))
    }

    private static func firstChild(of parent: pid_t) -> pid_t? {
        var children = [pid_t](repeating: 0, count: 16)

        let bytes = children.withUnsafeMutableBufferPointer { buffer in
            proc_listchildpids(parent, buffer.baseAddress, Int32(buffer.count * MemoryLayout<pid_t>.stride))
        }

        guard bytes > 0 else {
            return nil
        }

        return children.first { $0 > 0 }
    }

    /// The file name of the process's executable, or its process id when the system will not say.
    private static func name(of process: pid_t) -> String {
        // PROC_PIDPATHINFO_MAXSIZE is 4 * MAXPATHLEN; Swift does not import that macro.
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))

        guard proc_pidpath(process, &path, UInt32(path.count)) > 0 else {
            return String(process)
        }

        return URL(fileURLWithPath: String(cString: path)).lastPathComponent
    }
}
