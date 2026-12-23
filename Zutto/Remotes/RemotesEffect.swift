//
//  RemotesEffect.swift
//  Zutto
//

/// Side effects of knowing the remote machines.
nonisolated enum RemotesEffect: Equatable, Sendable {
    /// Read the list of machines. The answer comes back as `loaded` or `loadFailed`.
    case load

    /// Change one machine in the list. The answer comes back as `written` or
    /// `writeFailed`.
    case write(RemotesEdit)

    /// Enter the line that logs in to this machine in the shell of this tab, which
    /// is on this Mac. `ssh` asks the person there for what it needs, and leaves the
    /// connection behind that the machine's tabs then ride.
    case logIn(RemoteMachine, inTab: WorkspaceTab.ID)

    /// End the connection every tab of this machine shares, at once: the machine is
    /// switched off, gone from the list, or reached elsewhere from now on. The
    /// sessions on it run on.
    case disconnect(RemoteMachine)

    /// End every shared connection this launch knows, whatever it is doing: the
    /// app quits. The sessions on the machines run on.
    case disconnectAll
}
