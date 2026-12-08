//
//  DaemonWatching.swift
//  Hangar
//

/// Says whether the daemon that keeps this Mac's catalog can be used, and has it
/// running when the window asks. The live one is `DaemonReadiness`; a test and the
/// app that hosts the tests are handed a fake.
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
