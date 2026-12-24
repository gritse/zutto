//
//  CatalogPhase.swift
//  Zutto
//

/// Where the window is with a machine's catalog.
///
/// ```
/// connecting ──(subscribe answered)──► ready
///     ▲  │                               │
///     │  └───────────────────────────────┴──► reconnecting ──(the wait, a wake)──┐
///     │                                  │                                       │
///     │                                  └──► unreachable ──Retry──┐             │
///     └────────────────────────────────────────────────────────────┴─────────────┘
/// ```
public nonisolated enum CatalogPhase: Equatable, Sendable {
    /// Connecting to the agent, and waiting for the answer to `subscribe`. A machine
    /// the app left is in it too, with no connection being made, until the app is
    /// back (`CatalogAction.left`, `returned`).
    case connecting

    /// Subscribed: the mirror follows what the agent tells, and changes are asked.
    case ready

    /// The connection ended, or the agent was not reached, for this reason, and the
    /// window tries again by itself after a wait (`CatalogRetry`), or at once when
    /// the person asks. What it showed stays, and nothing of it is changed meanwhile.
    case reconnecting(CatalogTrouble)

    /// The agent could not be reached, for this reason, and no more tries are made
    /// until the person asks for one. Nothing is started in its place.
    case unreachable(CatalogTrouble)

    /// Why the agent is not reached now, or `nil` while it is, or is being connected to.
    var trouble: CatalogTrouble? {
        switch self {
        case .connecting, .ready: nil
        case .reconnecting(let trouble), .unreachable(let trouble): trouble
        }
    }
}
