//
//  ConnectionsAsking.swift
//  ZuttoEngine
//

/// What came of deciding whether machines' connections may be asked for: the
/// effects, and the machines that may be asked now. The engine makes no try of its
/// own: `mobileReduce` has whoever follows each of these machines' agents ask
/// (`MobileState.ask`), and what that one asks rides the connection.
nonisolated struct ConnectionsAsking: Equatable, Sendable {
    /// A machine that may be asked now, and on whose word.
    struct Machine: Equatable, Sendable {
        let id: ZuttoEngine.Machine.ID

        /// Whether the person asked, or did what the connection waited for; or a
        /// return to the app asks again what leaving it may have mended, which is a
        /// try as theirs to whoever follows the agent. Otherwise the machine is asked
        /// by itself, and what waits for the person or for its own next try waits on.
        let onThePersonsWord: Bool
    }

    var effects: [ConnectionsEffect] = []
    var machines: [Machine] = []

    static let nothing = ConnectionsAsking()

    static func + (one: ConnectionsAsking, other: ConnectionsAsking) -> ConnectionsAsking {
        ConnectionsAsking(effects: one.effects + other.effects, machines: one.machines + other.machines)
    }
}
