//
//  CatalogEffect.swift
//  Hangar
//

import HangarRelay

/// Side effects of mirroring a machine's catalog.
nonisolated enum CatalogEffect: Equatable, Sendable {
    /// Connect to the machine's agent and say `hello`. The answer comes back as
    /// `connected`, or as `unreachable` after a few tries.
    case connect(CatalogMachine)

    /// Send a request to the machine's agent. Its reply comes back as `replied`; one
    /// that is not answered on a connection that ends is sent again, with the same
    /// id, on the next.
    case send(CatalogMachine, CatalogRequest)
}
