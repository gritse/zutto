//
//  SessionHolding.swift
//  Zutto Agent
//

import ZuttoRelay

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
    ///   as a session of the catalog's has one from its start.
    func start(socket: String, shell: HolderShell) async -> SessionStarter.Outcome

    /// Ends the holder of a session the catalog no longer has, also one that is
    /// still being started, once it listens.
    func end(socket: String)

    /// Ends the holders of these sockets, also those being started, once they
    /// listen, and those the agent does not know yet, and returns once every holder
    /// told to end is gone: one still there after the limit is killed.
    ///
    /// - Returns: Whether what runs could be told: `false` when the system did not
    ///   say which holders run, so that one the agent does not know may be left.
    func endAll(_ sockets: [String], within limit: Duration) async -> Bool

    /// What is called when a holder ended or did not start: what runs may then
    /// differ from the catalog.
    var whenChanged: (@MainActor () -> Void)? { get set }

    /// What is called with what the holder of a socket told its watcher
    /// (`HolderStatusWatch`).
    var whenHeard: (@MainActor (String, HolderStatusWatch.Heard) -> Void)? { get set }

    /// The holder that runs on a socket, or `nil` for none.
    func holder(at socket: String) -> HolderProcess?

    /// Whether the holder that runs on a socket runs the program of another copy of
    /// the agent than its own, one from before an update, whose daemon handed the
    /// catalog over: `false` for no holder, one being started and one being ended. A
    /// holder the agent started is its own.
    func isOutdated(at socket: String) -> Bool

    /// Whether the shell of the last holder on a socket ended by itself, with an exit
    /// status, as its watcher heard: a session that ended so is closed.
    func shellEndedByItself(at socket: String) -> Bool

    /// Waits until every holder's watch said what its program reports, a while at
    /// most.
    func firstReports(within limit: Duration) async

    /// Has every holder that is watched, now and from here on, told the colors of the
    /// Zutto on this Mac, which its session takes while no window shows it
    /// (`WireFeature.watch`).
    func restyle(with colors: WindowColors)
}
