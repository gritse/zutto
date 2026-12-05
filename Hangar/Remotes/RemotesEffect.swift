//
//  RemotesEffect.swift
//  Hangar
//

/// Side effects of knowing the remote machines.
nonisolated enum RemotesEffect: Equatable, Sendable {
    /// Read the list of machines. The answer comes back as `loaded` or `loadFailed`.
    case load
}
