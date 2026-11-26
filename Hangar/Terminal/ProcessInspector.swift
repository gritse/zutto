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

    /// Whether the shell has the terminal's foreground: it sits at its prompt and takes
    /// what is typed. A job it runs in the background does not change that.
    ///
    /// - Parameters:
    ///   - shell: The process id of the shell.
    ///   - descriptor: The file descriptor of the shell's terminal.
    static func isShellInForeground(shell: pid_t, descriptor: Int32) -> Bool {
        shell > 0 && tcgetpgrp(descriptor) == shell
    }

    /// The directory the process is working in, or `nil` when the system will not say:
    /// the process is gone, or it belongs to someone else.
    ///
    /// A shell starts as a copy of this app and only then moves to its directory and
    /// becomes the shell. Until that has happened the answer is `nil` too, because the
    /// directory would be the app's, not the shell's.
    static func currentDirectory(of process: pid_t) -> String? {
        guard process > 0, executablePath(of: process) != executablePath(of: getpid()) else {
            return nil
        }

        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)

        guard proc_pidinfo(process, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else {
            return nil
        }

        let path = withUnsafeBytes(of: info.pvi_cdir.vip_path) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }

        return path.hasPrefix("/") ? path : nil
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
        guard let path = executablePath(of: process) else {
            return String(process)
        }

        return URL(fileURLWithPath: path).lastPathComponent
    }

    /// The full path of the process's executable, or `nil` when the system will not say.
    private static func executablePath(of process: pid_t) -> String? {
        // PROC_PIDPATHINFO_MAXSIZE is 4 * MAXPATHLEN; Swift does not import that macro.
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))

        guard proc_pidpath(process, &path, UInt32(path.count)) > 0 else {
            return nil
        }

        return String(cString: path)
    }
}
