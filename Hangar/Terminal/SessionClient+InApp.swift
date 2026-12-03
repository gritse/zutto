//
//  SessionClient+InApp.swift
//  Hangar
//

// A session inside the app: the session side and its end of the protocol run in this
// process, and the client reaches them over a pipe in memory. Everything a tab on the
// relay does goes through the protocol this way, before a session is a process of its
// own (issue 59), which only puts another transport and another start here.

extension SessionClient {
    /// A client with a session of its own, which runs inside the app for as long as
    /// the client holds the connection.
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
