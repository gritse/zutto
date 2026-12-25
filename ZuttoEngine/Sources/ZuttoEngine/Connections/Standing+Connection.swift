//
//  Standing+Connection.swift
//  ZuttoEngine
//

internal import ZuttoSSH

nonisolated extension Standing {
    /// Where the app stands with a machine, by where the engine is with its
    /// connection. A machine that nothing was asked of yet is connecting.
    ///
    /// A machine whose link the engine let go, as nothing rode it, stays connected:
    /// nothing went wrong, and the link is made again for whoever asks.
    init(_ phase: ConnectionPhase?) {
        switch phase {
        case nil, .idle, .trying:
            self = .connecting(.reaching)

        case .open, .doubted, .resting:
            self = .connected

        // The machine was reached before, and does not answer now.
        case .unproven:
            self = .troubled(Trouble(.noAnswer))

        // Nothing was asked of the machine, so it failed before the machine was reached.
        case .withoutKey:
            self = .troubled(Trouble(.phoneKeyUnusable, at: .reaching))

        // Nothing is known of the machine, and nothing asks it for a while: to the
        // person it is one that did not answer, which they can have tried again.
        case .heldBack:
            self = Standing(.failed(.noAnswer))

        case .failed(let trouble):
            self = Trouble(of: trouble).map(Standing.troubled) ?? .connecting(.reaching)
        }
    }
}
