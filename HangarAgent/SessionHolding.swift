//
//  SessionHolding.swift
//  Hangar Agent
//

import HangarRelay

/// What starts and ends the holders of the catalog's sessions, for the keeper
/// (`CatalogKeeper`): the agent's own (`Holders`), or a test's that starts nothing.
///
/// The keeper asks for a holder only once the catalog has its session as running,
/// on the disk and told (write before spawn), and for its end once the session is
/// gone from it.
@MainActor
protocol SessionHolding: AnyObject {
    /// Starts the holder of a session, and says once it listens, or why not.
    func start(socket: String) async -> SessionStarter.Outcome

    /// Ends the holder of a session the catalog no longer has, also one that is
    /// still being started.
    func end(socket: String)

    /// Keeps the catalog's sessions and the holders that run in step from here on
    /// (`CatalogReconciler`): at once, after a holder ends, and at each `look`.
    func keep(_ keeper: CatalogKeeper)

    /// Looks again whether the catalog's sessions and the holders that run agree.
    func look()
}
