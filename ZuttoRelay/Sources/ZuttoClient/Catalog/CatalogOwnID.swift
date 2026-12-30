//
//  CatalogOwnID.swift
//  Zutto
//

/// Every id below 1 that is taken on a connection to an agent. What a window asks for the
/// person counts up from 1 (`MachineCatalog.asked`); what an app asks for itself has
/// one of these, whose replies change nothing. They are named here, all of them, so that
/// no two askers take the same: a reply taken for another's leaves its own request
/// waiting, and a request that waits too long has a good connection given up.
public nonisolated enum CatalogOwnID {
    /// What a window tells an agent of who is at its Mac (`presence`), again and again. The
    /// app's, as its settings are. An agent before 0.1.12 refuses it, which is no fault.
    public static let presence = 0

    /// The heartbeat's `ping` (`CatalogHandler`).
    static let ping = -1

    /// The settings a window tells an agent. The app's, which its handler has no part in:
    /// it is sent, waited for and answered as any request of the window's.
    public static let settings = -2

    /// The `ping` of the first look at a connection after a sleep
    /// (`CatalogHandler.beginCheck`). Each later look of the same handler takes the next
    /// one down, so everything from here down is the looks', and nobody else's. It leaves
    /// room above it: -3 to -99 are for others that are named here.
    static let firstCheck = -100
}
