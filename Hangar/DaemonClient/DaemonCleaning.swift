//
//  DaemonCleaning.swift
//  Hangar
//

import HangarRelay

/// Takes away the copies of Hangar Agent that are of no use any more. The live one
/// looks at the copies and their daemons (`DaemonCleanup`); a test and the app that
/// hosts the tests are handed a fake.
protocol DaemonCleaning: AnyObject {
    /// Starts the clean-up in the background, and returns at once.
    ///
    /// - Parameter keepsLoginJob: Whether sessions are switched on
    ///   (`background-sessions`): otherwise no copy is left to start at login.
    func start(keepsLoginJob: Bool)

    /// The holders of sessions in this build's sessions' folder whose sockets are
    /// none of these, and that are older than a start takes: those older Hangars
    /// left, which no catalog has (`DaemonCleanup+Leftovers`).
    func leftovers(besides sockets: Set<String>) -> [HolderProcess]

    /// Ends what is left of the agent on this Mac once its sessions are closed:
    /// takes every login job away, boots out the launch agent of every agent of
    /// this build the system has and the one Hangar had before Hangar Agent, and
    /// ends these holders, killing those still there after a holder's end time.
    ///
    /// - Returns: The labels of this build's agents still loaded afterwards, none
    ///   when it is done, or `nil` when the system does not say.
    func endEverything(leftovers: [HolderProcess]) async -> [String]?
}
