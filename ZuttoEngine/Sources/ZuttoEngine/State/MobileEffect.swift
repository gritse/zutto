//
//  MobileEffect.swift
//  ZuttoEngine
//

/// The side effects of the engine: each part's own, carried unchanged.
nonisolated enum MobileEffect: Equatable, Sendable {
    case machines(MachinesEffect)
    case connections(ConnectionsEffect)
    case presence(PresenceEffect)
}
