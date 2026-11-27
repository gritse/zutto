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

    /// The program in the terminal's foreground, or `nil` when the shell itself is
    /// there, at its prompt.
    ///
    /// A program the shell runs leads a process group of its own, so the id of the
    /// foreground group is the id of that program's process.
    ///
    /// - Parameters:
    ///   - shell: The process id of the shell.
    ///   - descriptor: The file descriptor of the shell's terminal.
    static func foregroundProgram(shell: pid_t, descriptor: Int32) -> RunningProgram? {
        guard shell > 0 else {
            return nil
        }

        let foreground = tcgetpgrp(descriptor)

        guard foreground > 0, foreground != shell, let executable = executablePath(of: foreground) else {
            return nil
        }

        return RunningProgram(pid: foreground, executable: executable, environment: environment(of: foreground))
    }

    /// The variables the process was started with, or none when the system will not say:
    /// the process is gone, it belongs to someone else, or it is one of the system's own
    /// programs, whose environment the system keeps to itself. A variable the process
    /// set for itself later is not among them.
    static func environment(of process: pid_t) -> [String: String] {
        var name: [Int32] = [CTL_KERN, KERN_PROCARGS2, process]
        var size = 0

        guard sysctl(&name, UInt32(name.count), nil, &size, nil, 0) == 0, size > 0 else {
            return [:]
        }

        var bytes = [UInt8](repeating: 0, count: size)

        guard sysctl(&name, UInt32(name.count), &bytes, &size, nil, 0) == 0 else {
            return [:]
        }

        return environment(inArguments: bytes.prefix(size))
    }

    /// The variables in what the system keeps of a process's start: the number of its
    /// arguments, the path of its executable, the arguments and then the variables, each
    /// ended by a zero byte. Zero bytes also fill the gap after the path.
    static func environment(inArguments bytes: ArraySlice<UInt8>) -> [String: String] {
        let countSize = MemoryLayout<Int32>.size

        guard bytes.count > countSize else {
            return [:]
        }

        var argumentCount = bytes.prefix(countSize).reversed().reduce(0) { $0 << 8 | Int($1) }
        var rest = bytes.dropFirst(countSize)

        // The executable's path, and the padding after it.
        rest = rest.drop { $0 != 0 }
        rest = rest.drop { $0 == 0 }

        var variables: [String: String] = [:]

        while let end = rest.firstIndex(of: 0) {
            let text = String(decoding: rest[..<end], as: UTF8.self)

            rest = rest[(end + 1)...]

            // An argument can be empty. A variable cannot, so an empty one ends them.
            if argumentCount > 0 {
                argumentCount -= 1

                continue
            }

            guard let separator = text.firstIndex(of: "=") else {
                break
            }

            variables[String(text[..<separator])] = String(text[text.index(after: separator)...])
        }

        return variables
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
