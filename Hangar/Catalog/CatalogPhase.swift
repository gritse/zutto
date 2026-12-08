//
//  CatalogPhase.swift
//  Hangar
//

/// Where the window is with a machine's catalog.
///
/// ```
/// connecting ──► ready ──► (a hand-over: reconnects, stays ready)
///     │            │
///     └────────────┴──► unreachable ──Retry──► connecting
/// ```
nonisolated enum CatalogPhase: Equatable, Sendable {
    /// Connecting to the agent, and waiting for its snapshot.
    case connecting

    /// Subscribed: the mirror follows what the agent tells.
    case ready

    /// The agent could not be reached, for this reason, and no more tries are made
    /// until the person asks for one. Nothing is started in its place.
    case unreachable(String)
}
