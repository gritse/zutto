//
//  SessionServer.swift
//  Hangar
//

/// The session's end of the session protocol: it reads what a window sends and calls
/// the session side with it, and writes what the session side has for the window.
///
/// ```
/// window ──► transport ──► requests ──► RelaySession
///    ▲                                      │ outputs
///    └────────── transport ◄── frames ◄─────┘
/// ```
///
/// An actor, because both directions run at once and neither may wait for the other:
/// credit has to reach the session while output is on its way out. Nothing here blocks.
/// The requests are carried out one at a time, in the order they were read, so the
/// session is called from one place, as it asks to be.
///
/// It serves one connection, and holds the session for as long as that lasts.
///
/// What happens to the connection is said to a log it is handed, as words: in a process
/// of its own nobody else hears why a connection ended. The log is a closure, so that
/// this folder still knows nothing of the system's.
///
/// How a window's requests are read and carried out is in
/// `SessionServer+Requests.swift`, which is why what that file uses here is not private.
actor SessionServer {
    /// What is kept about one connection: everything here starts anew with the next
    /// one, once a session outlives its window (issue 57).
    nonisolated struct Connection {
        var reader = WireFrameReader()

        /// Whether the window has said `hello`, which it has to before anything else.
        var hasWindowHello = false

        /// How many bytes of output were sent to the window and not given back by it
        /// yet. What a window gives back beyond that, it was never sent.
        var unshown = 0

        /// Whether the connection is over: the session said why it ends it, or the
        /// window is gone. Nothing is sent after that, so that the reason a session
        /// gives is the last frame the window gets.
        var isOver = false
    }

    let session: RelaySession
    let transport: any WireTransport

    /// What this side says of itself.
    let hello: WireHello

    /// Takes what happens to the connection, in words for a log.
    let log: @Sendable (String) -> Void

    var connection = Connection()

    /// - Parameter log: Takes what happens to the connection, in words for a log:
    ///   reasons and numbers, never what was typed or printed.
    init(
        session: RelaySession,
        transport: any WireTransport,
        hello: WireHello = .current,
        log: @escaping @Sendable (String) -> Void = { _ in }
    ) {
        self.session = session
        self.transport = transport
        self.hello = hello
        self.log = log
    }

    /// Serves the connection until it ends: the window lets go, the transport ends, or
    /// the window sends what cannot be read. Call it once.
    func run() async {
        send(.hello(hello))

        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                await self.forwardOutputs()
            }

            await readRequests()
            connectionEnded()
        }

        transport.close()
    }

    /// The connection is over, however it ended. The window is gone, so the session
    /// is let go of: its outputs end, and with them the task that forwards them. Once
    /// nothing holds the session, a shell that still runs ends with it.
    private func connectionEnded() {
        connection.isOver = true

        session.close()
    }

    // MARK: To the window

    private func forwardOutputs() async {
        for await output in session.outputs {
            forward(output)
        }
    }

    /// Sends one output, all of its frames at once, and settles what of it the window
    /// will not give back.
    private func forward(_ output: RelayOutput) {
        // What comes out after the end has nobody to go to, and nobody waits for it.
        guard !connection.isOver else {
            return
        }

        send(.output(output))

        guard case .shellPrinted(let bytes, let read) = output else {
            return
        }

        // The window gives back the bytes it gets. The rest of what the shell printed
        // for them never travels, so nobody else gives it back: a question that was
        // answered here, and everything while the tab has no terminal. It can be less
        // than nothing, when bytes that were held back for an earlier output go out.
        connection.unshown += bytes.count

        if read != bytes.count {
            session.giveBack(read - bytes.count)
        }
    }

    /// Sends what the session tells, unless the connection is over. The end a
    /// session puts to the connection is the last thing sent.
    func send(_ event: SessionEvent) {
        guard !connection.isOver else {
            return
        }

        if case .closed = event {
            connection.isOver = true
        }

        transport.send(WireFrame.encoded(event.frames))
    }
}
