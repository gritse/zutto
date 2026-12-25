//
//  Standing.swift
//  ZuttoEngine
//

/// Where the app stands with a machine.
public nonisolated enum Standing: Hashable, Sendable {
    case connecting(ConnectionStage)

    /// Zutto on the machine answers and tells what is open there: its list is live, a change there shows here within
    /// a moment, and so does its going. It is asked every few seconds whether it is still there while it says nothing.
    case connected

    /// Zutto on the machine hands over to a newer one, as after an update there: a moment, and it is tried again by
    /// itself.
    case updating

    /// It stays through the tries the engine makes by itself (`Trouble.isTriedAgain`).
    case troubled(Trouble)
}
