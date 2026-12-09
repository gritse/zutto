//
//  ProcessFacts.swift
//  Hangar
//

import Darwin
import Foundation

/// What runs in a terminal, read from outside the process that holds it: the shell
/// is that process's child, the program in the foreground is the terminal's
/// foreground process group, and the directory is the shell's. Hangar Agent reads
/// a holder's so (`CatalogFacts`), and the app a tab of its own.
///
/// Only processes of this user can be read: another's say nothing.
public nonisolated enum ProcessFacts {
    /// What runs in the terminal of a holder, or `nil` when it has no shell, or
    /// the shell cannot be read.
    public static func of(holder pid: pid_t) -> CatalogFacts? {
        guard let shell = firstChild(of: pid), let info = info(of: shell) else {
            return nil
        }

        // At its prompt the shell's own group has the terminal. A program it runs
        // gets a group of its own and takes the terminal from it, and leads it.
        let foreground = info.e_tpgid > 0 ? pid_t(info.e_tpgid) : shell
        let atPrompt = foreground == pid_t(info.pbi_pgid)

        return CatalogFacts(
            directory: currentDirectory(of: shell),
            executable: executablePath(of: atPrompt ? shell : foreground),
            pid: atPrompt ? shell : foreground,
            atPrompt: atPrompt
        )
    }

    /// A process's program, its full path.
    public static func executablePath(of process: pid_t) -> String? {
        // PROC_PIDPATHINFO_MAXSIZE is 4 * MAXPATHLEN; Swift does not import that macro.
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))

        guard process > 0, proc_pidpath(process, &path, UInt32(path.count)) > 0 else {
            return nil
        }

        return String(cString: path)
    }

    /// The directory a process is in.
    public static func currentDirectory(of process: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)

        guard process > 0, proc_pidinfo(process, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else {
            return nil
        }

        let path = withUnsafeBytes(of: info.pvi_cdir.vip_path) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }

        return path.hasPrefix("/") ? path : nil
    }

    /// The first child a process has, or `nil` for none.
    public static func firstChild(of parent: pid_t) -> pid_t? {
        var children = [pid_t](repeating: 0, count: 16)

        let bytes = children.withUnsafeMutableBufferPointer { buffer in
            proc_listchildpids(parent, buffer.baseAddress, Int32(buffer.count * MemoryLayout<pid_t>.stride))
        }

        guard parent > 0, bytes > 0 else {
            return nil
        }

        return children.first { $0 > 0 }
    }

    /// The parent of a process, or `nil` when it cannot be read.
    public static func parent(of process: pid_t) -> pid_t? {
        guard process > 0, let info = info(of: process) else {
            return nil
        }

        return pid_t(info.pbi_ppid)
    }

    /// A process's environment, as it was started with it.
    public static func environment(of process: pid_t) -> [String: String] {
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

    /// The environment in what the system tells of a process's arguments: the count
    /// of arguments, the program's path and its padding, the arguments, then the
    /// variables, each ended by a zero.
    public static func environment(inArguments bytes: ArraySlice<UInt8>) -> [String: String] {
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

    private static func info(of process: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)

        guard proc_pidinfo(process, PROC_PIDTBSDINFO, 0, &info, size) == size else {
            return nil
        }

        return info
    }
}
