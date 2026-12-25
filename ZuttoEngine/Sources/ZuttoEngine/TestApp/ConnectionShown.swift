//
//  ConnectionShown.swift
//  ZuttoEngine
//

/// A machine's connection as the engine's test app shows it, to whoever tries the
/// engine by hand: which connection it is and where the engine is with it. An app's
/// screens read `Machine.standing`, and never this.
nonisolated struct ConnectionShown: Hashable, Sendable {
    /// The connection's number: another one only when the machine is reached
    /// elsewhere or as somebody else. `nil` while the machine has no connection.
    let number: Int?

    /// Where the engine is with it, as a word.
    let phase: String

    /// Whether the app counts as there. Otherwise nothing is asked of a machine.
    let isThere: Bool
}

nonisolated extension ConnectionShown {
    init(_ record: ConnectionRecord?, isThere: Bool) {
        number = record?.number
        self.isThere = isThere

        phase = switch record?.phase {
        case nil: "none"
        case .idle: "idle"
        case .trying: "trying"
        case .open: "open"
        case .doubted: "doubted"
        case .resting: "resting"
        case .unproven: "unproven"
        case .failed: "failed"
        case .withoutKey: "without a key"
        case .heldBack: "held back"
        }
    }
}
