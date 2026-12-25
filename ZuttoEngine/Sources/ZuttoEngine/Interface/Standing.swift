//
//  Standing.swift
//  ZuttoEngine
//

/// Where the app stands with a machine.
public nonisolated enum Standing: Hashable, Sendable {
    case connecting(ConnectionStage)

    /// So far: the machine took the connection when it was last made. It was reached,
    /// showed the host key that is trusted and took this phone's key for the user.
    ///
    /// Nothing watches the machine meanwhile. Nothing rides the connection yet, so
    /// the engine lets it go after half a minute, and the machine stays `.connected`
    /// without one: a machine that went away since still reads so, until the
    /// connection is made again, which is at each return to the app, when the network
    /// changes and when the person asks. Only while the connection is there is its
    /// end by the machine or the network a trouble at once.
    case connected

    /// Its agent hands over to a newer one: a moment. Nothing says it yet.
    case updating

    case troubled(Trouble)
}
