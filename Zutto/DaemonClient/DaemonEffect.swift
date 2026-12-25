//
//  DaemonEffect.swift
//  Zutto
//

import ZuttoRelay

/// Side effects of knowing where Zutto's daemon stands.
nonisolated enum DaemonEffect: Equatable, Sendable {
    /// Look where the daemon stands now. The answer comes back as
    /// `standingChanged`, when it differs from what was said last. Nothing is
    /// installed by looking.
    case check

    /// Have the daemon running, whatever was tried before: the person asked to try
    /// the agent again. The answer comes back as `standingChanged`.
    case prepare

    /// Take away the copies of Zutto Agent that are of no use any more, in the
    /// background, and the login jobs too unless sessions are switched on; with them
    /// on, put the keeper's login job back when it is missing. Nothing comes back.
    case cleanUp(keepsLoginJob: Bool)

    /// Find the holders of sessions in this build's sessions' folder that none of
    /// these sockets is, left by older Zuttos: nobody's sessions. The answer comes
    /// back as `leftoversFound`.
    case findLeftovers(besides: Set<String>)

    /// Once this Mac's agent ended every session: boot out the launch agent of every
    /// copy of the agent, and the one Zutto had before it, take the login jobs
    /// away, and end these holders. The answer comes back as `everythingEnded`.
    case endEverything(leftovers: [HolderProcess])
}
