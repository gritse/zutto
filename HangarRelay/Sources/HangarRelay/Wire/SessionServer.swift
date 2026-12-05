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
/// It holds the session for as long as that lives, and serves one window after
/// another: a session outlives its window. `run` hands on what the session has for a
/// window, to whichever is connected, and `serve` takes one connection to its end.
/// One window is served at a time. A second one that connects replaces the first,
/// which is told so.
///
/// What decides how long a session lives is told to whoever made the server, as it
/// happens (`SessionServerEvent`): the server ends nothing but connections.
///
/// What happens to a connection is said to a log it is handed (`SessionLog`): in a
/// process of its own nobody else hears why a connection ended. The log is handed in,
/// so that this folder still knows nothing of the system's.
///
/// How a window's requests are read and carried out is in
/// `SessionServer+Requests.swift`, and how the session's outputs reach a window in
/// `SessionServer+Forwarding.swift`, which is why what those files use here is not
/// private.
actor SessionServer {
    /// What is kept about one connection. All of it starts anew with the next one.
    nonisolated struct Connection {
        /// Which connection of the session's life this is, counted from 1. What
        /// still runs for an earlier connection tells by it that it is not this one.
        let number: Int

        let transport: any WireTransport

        /// What the two sides have in common, once the window has said `hello`,
        /// which it has to before anything else.
        var agreement: WireAgreement?

        /// How many bytes of output were sent to the window and not given back by it
        /// yet. What a window gives back beyond that, it was never sent.
        var unshown = 0

        /// Whether the window was told that the shell ended.
        var knowsTheShellEnded = false
    }

    let session: RelaySession

    /// What this side says of itself.
    let hello: WireHello

    /// The machine the session runs on, on which its shell is chosen where a window
    /// leaves that to the session.
    let host: HostMachine

    /// Takes what happens to a connection, in words.
    let log: SessionLog

    /// Takes what decides how long the session lives. Called in this actor.
    let onEvent: @Sendable (SessionServerEvent) -> Void

    /// The connection that is being served, if one is.
    var connection: Connection?

    /// How many connections there were.
    var connectionCount = 0

    /// How many windows said `hello` whose place in the session's outputs has not
    /// come by yet (`RelayOutput.windowConnected`). While one is awaited, what comes
    /// out is from before the session knew of the window that is connected now: it
    /// was for the window before, as the news that that one is gone, or a paint it
    /// had asked for. The window that is there gets none of it.
    var awaitedWindows = 0

    /// Whether a window had the shell started. A session has one shell.
    var hasStarted = false

    /// How the shell ended, once it has: the output that said so. A window that
    /// connected while it was on its way is told it at its place in the outputs.
    var shellEnd: RelayOutput?

    /// The connection that was ended last, which may still be writing what it was
    /// told at its end.
    var lastEnded: (any WireTransport)?

    /// - Parameters:
    ///   - host: The machine the session runs on, as whoever made the session's
    ///     process read it from the system. A test says what the machine is.
    ///   - log: Takes what happens to a connection: reasons and numbers, never what
    ///     was typed or printed.
    ///   - onEvent: Takes what decides how long the session lives.
    init(
        session: RelaySession,
        hello: WireHello = .current,
        host: HostMachine,
        log: SessionLog = .none,
        onEvent: @escaping @Sendable (SessionServerEvent) -> Void = { _ in }
    ) {
        self.session = session
        self.hello = hello
        self.host = host
        self.log = log
        self.onEvent = onEvent
    }

    /// Hands on what the session has for a window, for as long as the session lives:
    /// until its outputs end. Call it once, in a task that is never cancelled:
    /// cancelling the task that reads a stream ends the stream, and the session
    /// would tell nobody anything any more.
    func run() async {
        for await output in session.outputs {
            forward(output)
        }
    }

    /// Serves one window, to the end of its connection: the window lets go, the
    /// transport ends, the window sends what cannot be read, another window connects,
    /// or the connection is ended from outside. The session and its shell go on.
    ///
    /// Call it for each connection in a task of its own: the next call replaces the
    /// connection this one serves.
    func serve(_ transport: any WireTransport) async {
        if connection != nil {
            log.notice("Another window connected: the one before is told so")
            endConnection(telling: .replacedByAnotherWindow)
        }

        connectionCount += 1

        let number = connectionCount

        connection = Connection(number: number, transport: transport)
        send(.hello(hello))

        let close = await readRequests(of: number, from: transport)

        // A connection that another window replaced, or that was ended from outside,
        // is over already, and what is there now is not this one.
        guard connection?.number == number else {
            return
        }

        endConnection(telling: close)
    }

    /// Ends the connection that is being served, from outside, as a signal does. The
    /// window is told why, as the last thing it is sent.
    func endConnection(_ close: WireClose) {
        endConnection(telling: close)
    }

    /// Returns once what was sent last to the connection that ended last has left,
    /// the reason it was ended for among it. A process that is about to exit waits
    /// for it.
    func drained() async {
        await lastEnded?.drained()
    }

    /// Runs `body` in this actor, where the session's shell is started: no shell is
    /// started while it runs. Whatever makes a descriptor does it here, because a
    /// descriptor is closed for a new program only once it was told to be, and a
    /// shell that was started in between would hold it. It holds because the shell's
    /// process is made inside the call that starts it (`ShellRunning.start`), which
    /// is made in this actor.
    func withoutForking<Result: Sendable>(_ body: @Sendable () -> Result) -> Result {
        body()
    }

    /// The connection is over, however it ended: the window is told why, if the
    /// session ends it, and the session has no window from here on. Its shell runs on.
    ///
    /// - Parameter close: Why the session ends the connection, or `nil` when the
    ///   window ended it.
    func endConnection(telling close: WireClose?) {
        guard let ended = connection else {
            return
        }

        if let close {
            send(.closed(close))
        }

        connection = nil
        lastEnded = ended.transport

        // What the window was sent and will not give back any more.
        if ended.unshown > 0 {
            session.giveBack(ended.unshown)
        }

        // A window that never said hello was no window to the session.
        if ended.agreement != nil {
            session.windowDisconnected()
        }

        ended.transport.close()
        onEvent(.windowGone)
    }

    /// Sends what the session tells to the window that is connected, if one is.
    func send(_ event: SessionEvent) {
        connection?.transport.send(WireFrame.encoded(event.frames))
    }
}
