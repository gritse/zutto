//
//  RemotesEffect.swift
//  Hangar
//

/// Side effects of knowing the remote machines.
nonisolated enum RemotesEffect: Equatable, Sendable {
    /// Read the list of machines. The answer comes back as `loaded` or `loadFailed`.
    case load

    /// End the connection every tab of this machine shares, at once: the machine is
    /// switched off, gone from the list, or reached elsewhere from now on. The
    /// sessions on it run on.
    case disconnect(RemoteMachine)
}
