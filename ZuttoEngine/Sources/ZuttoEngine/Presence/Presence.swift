//
//  Presence.swift
//  ZuttoEngine
//

/// Whether the app is there. *Away* begins when the app goes to the background, not
/// when it only becomes inactive, as under Control Centre, the app switcher or a
/// question of the system's. *There* begins when it becomes active. Only a change
/// from away to there is a return.
nonisolated enum Presence: Equatable, Sendable {
    /// The app was not in front yet. Nothing is asked of a machine: a store that is
    /// made only reads what is kept.
    case notYet

    case there

    /// The app was left. Nothing is asked of a machine, and no connection is kept.
    case away
}
