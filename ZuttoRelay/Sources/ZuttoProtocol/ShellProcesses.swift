//
//  ShellProcesses.swift
//  Zutto
//

import Foundation

/// What a running shell is to the system: its own process, and whatever has the
/// foreground of its terminal. This is all of a shell's pty that leaves the side that
/// holds it, so that the system can be asked what the shell runs.
public nonisolated struct ShellProcesses: Equatable, Sendable, Codable {
    /// The process id of the shell. It leads a process group of its own. Zero for a
    /// moment after the shell ended, while the last of its output is read.
    public var shell: pid_t

    /// The process group in the foreground of the shell's terminal: the shell's own at
    /// its prompt, and that of a program it runs otherwise. Not positive when the system
    /// will not say.
    public var foreground: pid_t

    /// The names in a message, which a renamed property must not change.
    private enum CodingKeys: String, CodingKey {
        case shell, foreground
    }

    package init(shell: pid_t, foreground: pid_t) {
        self.shell = shell
        self.foreground = foreground
    }

    /// Whether the shell has the terminal's foreground: it sits at its prompt and takes
    /// what is typed. A job it runs in the background does not change that.
    public var isShellInForeground: Bool {
        shell > 0 && foreground == shell
    }
}
