//
//  DaemonCleaning.swift
//  Hangar
//

/// Takes away the copies of Hangar Agent that are of no use any more. The live one
/// looks at the copies and their daemons (`DaemonCleanup`); a test and the app that
/// hosts the tests are handed a fake.
protocol DaemonCleaning: AnyObject {
    /// Starts the clean-up in the background, and returns at once.
    ///
    /// - Parameter keepsLoginJob: Whether sessions are switched on
    ///   (`experimental-relay`): otherwise no copy is left to start at login.
    func start(keepsLoginJob: Bool)
}
