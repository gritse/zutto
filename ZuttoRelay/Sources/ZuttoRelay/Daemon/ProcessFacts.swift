//
//  ProcessFacts.swift
//  Zutto
//

import Foundation

/// What runs in a terminal, read from outside the process that holds it: the shell
/// is that process's child, the program in the foreground is the terminal's
/// foreground process group, and the directory is the shell's. Zutto Agent reads
/// a holder's so (`CatalogFacts`), and the app a tab of its own.
///
/// Only processes of this user can be read: another's say nothing.
public nonisolated enum ProcessFacts {
    /// What runs in the terminal of a holder, or `nil` when it has no shell, or
    /// the shell cannot be read.
    public static func of(holder pid: pid_t) -> CatalogFacts? {
        guard let shell = firstChild(of: pid), let groups = Platform.groups(of: shell) else {
            return nil
        }

        // At its prompt the shell's own group has the terminal. A program it runs
        // gets a group of its own and takes the terminal from it, and leads it.
        let foreground = groups.foreground > 0 ? groups.foreground : shell
        let atPrompt = foreground == groups.group

        return CatalogFacts(
            directory: currentDirectory(of: shell),
            executable: executablePath(of: atPrompt ? shell : foreground),
            pid: atPrompt ? shell : foreground,
            atPrompt: atPrompt
        )
    }

    /// A process's program, its full path.
    public static func executablePath(of process: pid_t) -> String? {
        Platform.executable(of: process)
    }

    /// The directory a process is in.
    public static func currentDirectory(of process: pid_t) -> String? {
        Platform.currentDirectory(of: process)
    }

    /// The first child a process has, or `nil` for none.
    public static func firstChild(of parent: pid_t) -> pid_t? {
        Platform.firstChild(of: parent)
    }

    /// The parent of a process, or `nil` when it cannot be read.
    public static func parent(of process: pid_t) -> pid_t? {
        Platform.parent(of: process)
    }

    /// A process's environment, as it was started with it.
    public static func environment(of process: pid_t) -> [String: String] {
        Platform.environment(of: process)
    }

    /// The environment in what macOS tells of a process's arguments
    /// (`KERN_PROCARGS2`): the count of arguments, the program's path and its
    /// padding, the arguments, then the variables, each ended by a zero.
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
}
