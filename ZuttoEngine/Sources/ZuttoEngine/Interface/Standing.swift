//
//  Standing.swift
//  ZuttoEngine
//

/// Where the app stands with a machine.
public nonisolated enum Standing: Hashable, Sendable {
    case connecting(ConnectionStage)

    /// So far: the last login was taken. The machine was reached, showed the host key
    /// that is trusted and took this phone's key for the user. The connection was
    /// ended again at once, and nothing watches the machine afterwards.
    case connected

    /// Its agent hands over to a newer one: a moment. Nothing says it yet.
    case updating

    case troubled(Trouble)
}
