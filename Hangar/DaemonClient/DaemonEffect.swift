//
//  DaemonEffect.swift
//  Hangar
//

/// Side effects of knowing where Hangar's daemon stands.
nonisolated enum DaemonEffect: Equatable, Sendable {
    /// Look where the agent stands now. The answer comes back as `standingChanged`,
    /// when it differs from what was said last. Nothing is registered by looking.
    case check

    /// Show System Settings ▸ General ▸ Login Items & Extensions.
    case openSettings
}
