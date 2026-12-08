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
/// gone from it. What runs is put in step with the catalog by the reconciler, which
/// the daemon owns (`DaemonCatalog`, `CatalogReconciler`): it is asked to look
/// whenever a holder ends or does not start.
@MainActor
protocol SessionHolding: AnyObject {
    /// Starts the holder of a session, and says once it listens, or why not. A
    /// second start of the same socket while one is under way gets the first's
    /// outcome.
    ///
    /// - Parameter shell: The shell the holder starts by itself before it listens,
    ///   as a session of the catalog's has one from its start, or `nil` for one the
    ///   first window starts (only tests start one so now).
    func start(socket: String, shell: HolderShell?) async -> SessionStarter.Outcome

    /// Ends the holder of a session the catalog no longer has, also one that is
    /// still being started, once it listens.
    func end(socket: String)

    /// What is called when a holder ended or did not start: what runs may then
    /// differ from the catalog.
    var whenChanged: (@MainActor () -> Void)? { get set }
}
