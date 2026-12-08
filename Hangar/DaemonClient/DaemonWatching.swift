//
//  DaemonWatching.swift
//  Hangar
//

/// Says who starts the sessions on this Mac, the daemon or the app itself, for the
/// window to tell the person when it is not the daemon. The live one is what has the
/// sessions started (`DaemonSessionStarter`); a test and the app that hosts the tests
/// are handed a fake.
protocol DaemonWatching: AnyObject {
    /// Called when the standing changed.
    var onStanding: (DaemonStanding) -> Void { get set }

    /// Looks where the daemon stands now, and says so through `onStanding`. It
    /// returns at once. The first look installs the agent when it is not there;
    /// none has the system start the daemon again.
    func check()

    /// Does what it takes to have the daemon running, as a session asked for does:
    /// installs, starts or installs the agent again, each remedy tried anew, as the
    /// person asked for it (Retry on this Mac's catalog). It returns at once.
    func prepare()
}
