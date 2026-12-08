//
//  DaemonEffect.swift
//  Hangar
//

/// Side effects of knowing where Hangar's daemon stands.
nonisolated enum DaemonEffect: Equatable, Sendable {
    /// Look where the daemon stands now. The answer comes back as
    /// `standingChanged`, when it differs from what was said last. Nothing is
    /// installed by looking.
    case check

    /// Have the daemon running, whatever was tried before: the person asked to try
    /// the agent again. The answer comes back as `standingChanged`.
    case prepare

    /// Take away the copies of Hangar Agent that are of no use any more, in the
    /// background, and the login jobs too unless sessions are switched on. Nothing
    /// comes back.
    case cleanUp(keepsLoginJob: Bool)
}
