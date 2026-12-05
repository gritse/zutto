//
//  SessionServer+OneWindow.swift
//  HangarTests
//

@testable import HangarRelay

// A session that ends with its one window, for a test that has the two ends of the
// protocol in its own process. A session process serves one window after another and
// decides itself when it is done (`SessionProcess`). Here nobody decides: when the
// window's connection ends, the session is let go of.

extension SessionServer {
    /// Serves one window over a transport, in tasks of its own, and lets go of the
    /// session when that window's connection ends, so that nothing holds the session
    /// after the test.
    ///
    /// - Parameter events: Takes what the server tells of its session. A test that
    ///   plays the shell waits for `windowConnected` before the shell prints: until a
    ///   window said `hello`, what a session has is for nobody.
    /// - Returns: A task that ends when the connection did and the session was let go of.
    @discardableResult
    static func servingOneWindow(
        of session: RelaySession,
        over transport: any WireTransport,
        hello: WireHello = .current,
        host: HostMachine = .sample,
        log: SessionLog = .none,
        events: Collected<SessionServerEvent>? = nil
    ) -> Task<Void, Never> {
        let server = SessionServer(session: session, hello: hello, host: host, log: log) { event in
            events?.add(event)
        }

        // Ends when the session's outputs do, which is when it is let go of below.
        Task {
            await server.run()
        }

        return Task {
            await server.serve(transport)

            session.close()
        }
    }
}
