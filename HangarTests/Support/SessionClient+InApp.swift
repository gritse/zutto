//
//  SessionClient+InApp.swift
//  HangarTests
//

@testable import Hangar

// A session inside the test's process: the session side and its end of the protocol
// run here, and the client reaches them over a pipe in memory. A test of a tab on the
// relay gets a whole session this way, with the real protocol in between, and starts
// no process for it. No tab of the app runs like this: each has a `hangar-session`.

extension SessionClient {
    /// A client with a session of its own, which runs inside the test's process for
    /// as long as the client holds the connection.
    static func inApp() -> SessionClient {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let server = SessionServer(session: RelaySession(), transport: sessionEnd)

        // The task only waits for the server, which works in an actor of its own. It
        // holds the server, and with it the session, until the connection ends: when
        // the client closes it, or is gone.
        Task {
            await server.run()
        }

        return SessionClient(transport: windowEnd)
    }
}
