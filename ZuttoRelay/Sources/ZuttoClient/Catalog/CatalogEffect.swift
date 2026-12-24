//
//  CatalogEffect.swift
//  Zutto
//

import ZuttoProtocol

/// Side effects of mirroring a machine's catalog.
public nonisolated enum CatalogEffect: Equatable, Sendable {
    /// Connect to the machine's agent and say `hello`, and again whenever the
    /// connection ends. The answer comes back as `connected`, or as `unreachable`
    /// after a few tries.
    case connect(CatalogMachine)

    /// Send a request to the machine's agent. Its reply comes back as `replied`.
    case send(CatalogMachine, CatalogRequest)

    /// End the connection to the machine's agent, and try no more: the app quits or
    /// is left, the machine leaves the window, or `connect` follows to make it anew.
    case disconnect(CatalogMachine)

    /// Try the machine's agent again after this wait, or at once when this Mac wakes
    /// from sleep before it is over: the answer comes back as `retryDue`. A later one
    /// for the same machine takes its place.
    case retryLater(CatalogMachine, after: Duration)
}

nonisolated extension CatalogEffect {
    /// The machine whose agent the effect is for.
    public var machine: CatalogMachine {
        switch self {
        case .connect(let machine), .send(let machine, _), .disconnect(let machine), .retryLater(let machine, _):
            machine
        }
    }
}
