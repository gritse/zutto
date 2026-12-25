//
//  Machine+TestApp.swift
//  ZuttoEngine
//

// A machine's connection for the engine's test app alone, as plain values: no type
// goes with it, so that the engine's own tests reach what is behind it as they reach
// everything else.

@_spi(ZuttoEngineDemo)
extension Machine {
    /// The number of its connection: another one only when the machine is reached
    /// elsewhere or as somebody else. `nil` while it has none.
    public var connectionNumber: Int? {
        connectionShown.number
    }

    /// Where the engine is with its connection, as a word.
    public var connectionPhase: String {
        connectionShown.phase
    }

    /// Whether the app counts as there. Otherwise nothing is asked of a machine.
    public var isAppThere: Bool {
        connectionShown.isThere
    }
}
