//
//  ProcessInspector.swift
//  Hangar
//

import Darwin
import Foundation
import HangarRelay

/// Looks at what a shell is running, by asking the system about its processes. It is
/// given process ids only, never a shell's pty.
nonisolated enum ProcessInspector {
    /// The name of a process the shell is running, or `nil` when the shell sits idle at its prompt.
    ///
    /// The program in the terminal's foreground comes first. Without one, a background
    /// job counts too, because it also ends when the terminal closes.
    static func runningProcess(of processes: ShellProcesses) -> String? {
        guard processes.shell > 0 else {
            return nil
        }

        // At its prompt the shell itself is in the foreground. A program it runs
        // gets a process group of its own and takes the foreground from it.
        if processes.foreground > 0, processes.foreground != processes.shell {
            return name(of: processes.foreground)
        }

        return firstChild(of: processes.shell).map(name(of:))
    }

    /// The program in the terminal's foreground, or `nil` when the shell itself is
    /// there, at its prompt.
    ///
    /// A program the shell runs leads a process group of its own, so the id of the
    /// foreground group is the id of that program's process.
    static func foregroundProgram(of processes: ShellProcesses) -> RunningProgram? {
        let foreground = processes.foreground

        guard processes.shell > 0, foreground > 0, foreground != processes.shell else {
            return nil
        }

        guard let executable = executablePath(of: foreground) else {
            return nil
        }

        return RunningProgram(pid: foreground, executable: executable, environment: environment(of: foreground))
    }

    /// The variables the process was started with, or none when the system will not say:
    /// the process is gone, it belongs to someone else, or it is one of the system's own
    /// programs, whose environment the system keeps to itself. A variable the process
    /// set for itself later is not among them.
    static func environment(of process: pid_t) -> [String: String] {
        ProcessFacts.environment(of: process)
    }

    /// The variables in what the system keeps of a process's start: the number of its
    /// arguments, the path of its executable, the arguments and then the variables, each
    /// ended by a zero byte. Zero bytes also fill the gap after the path.
    static func environment(inArguments bytes: ArraySlice<UInt8>) -> [String: String] {
        ProcessFacts.environment(inArguments: bytes)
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

        return ProcessFacts.currentDirectory(of: process)
    }

    private static func firstChild(of parent: pid_t) -> pid_t? {
        ProcessFacts.firstChild(of: parent)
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
        ProcessFacts.executablePath(of: process)
    }
}
