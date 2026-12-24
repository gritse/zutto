//
//  RemoteMachineKind.swift
//  Zutto
//

/// What a machine whose agent Zutto reaches is, which chooses the program its agent is
/// reached through and the wording. On the Mac it is what a machine's `kind` in
/// `remotes.json` says.
public nonisolated enum RemoteMachineKind: String, Equatable, Sendable {
    /// A Linux machine: `zutto-session` there, on the `PATH` a command run through
    /// `ssh` sees, or in `~/.local/bin`, is its agent, started by the connection.
    /// What a machine without `kind` is.
    case linux

    /// A Mac with Zutto: its Zutto Agent, reached through its link.
    case mac
}
