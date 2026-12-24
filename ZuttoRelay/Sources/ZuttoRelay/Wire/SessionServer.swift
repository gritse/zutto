//
//  SessionServer.swift
//  Zutto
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
/// One window is served at a time. A second one replaces the first, which is told
/// so, when it says `hello`: a connection that says it watches is no window, and
/// replaces nobody (`WireFeature.watch`, `SessionServer+Watching.swift`).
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
        /// Which Zutto the window belongs to, as watchers are told it: what its
        /// `hello` said, or a name of the connection's when it said none.
        var zutto = ""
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

    /// The connections that have not said `hello` yet, by their number: each becomes
    /// the window, or a watcher, when it does.
    var unGreeted: [Int: any WireTransport] = [:]

    /// The watchers, by their connection's number.
    var watchers: [Int: any WireTransport] = [:]

    /// The last watchers and unanswered connections that were ended, which may
    /// still be writing what they were told.
    var endedWatchers: [any WireTransport] = []

    /// The colors a watcher told last, which the session takes while no window is
    /// there (`SessionServer+WatcherColors.swift`).
    var watcherColors: WindowColors?

    /// The title and the program's status as the session told them last, which a
    /// watcher is told when it connects: the status with when each state of a record
    /// began (`entered`), as the session took the times, kept for as long as the
    /// session lives, so that every watcher, a later agent's too, is told the same
    /// times.
    var title: String?
    var programStatus: [RelayProgramStatus] = []

    /// What the shell is to be typed once it has shown its first prompt, until it is
    /// (`SessionServer+Typing.swift`).
    var typing: ShellTyping?

    /// The title each watcher was told last, by its connection's number, which it is
    /// not told again: none for a watcher that was told no title.
    var titlesTold: [Int: String] = [:]

    /// A title is told to the watchers once it held this long: a shell that names
    /// its tab after each command sets one as a command starts and takes it down at
    /// the prompt, and the name of a command that is over within a moment is never
    /// told (`SessionServer+Watching.swift`).
    let titleSettle: Duration

    /// A title that keeps changing, as a program's that turns, is told this long
    /// after its first change that was not told, at the latest, as it is then. One
    /// that is back at the title the watchers have before that is told at no time.
    let titleInterval: Duration

    /// The wait for a title to hold, with its number, by which a wait that was
    /// replaced while it ended knows that it is no longer the one, and when the
    /// first change that was not told came.
    var titleSettling: Task<Void, Never>?
    var titleSettlings = 0
    var titleUntoldSince: ContinuousClock.Instant?

    /// That the shell may be in another folder is told watchers at once, and then
    /// not again within this long, however often the shell says so: a program that
    /// floods the terminal with reports has the agent look at its shell this often
    /// at most (`SessionServer+Watching.swift`).
    let directoryInterval: Duration

    /// Holds the next such word back, and whether one waits.
    var directoryWait: Task<Void, Never>?
    var directoryWaits = false

    /// How long a connection has to say `hello`, and how many may wait to: one that
    /// does not is ended, and one beyond is not served.
    let helloTime: Duration
    static let unGreetedAtMost = 8

    /// How long after the shell's start a line it is handed is typed at the latest.
    let typingLastChance: Duration

    /// - Parameters:
    ///   - host: The machine the session runs on, as whoever made the session's
    ///     process read it from the system. A test says what the machine is.
    ///   - log: Takes what happens to a connection: reasons and numbers, never what
    ///     was typed or printed.
    ///   - onEvent: Takes what decides how long the session lives.
    init(
        session: RelaySession,
        hello: WireHello = .session,
        host: HostMachine,
        log: SessionLog = .none,
        titleSettle: Duration = .milliseconds(200),
        titleInterval: Duration = .seconds(1),
        directoryInterval: Duration = .milliseconds(100),
        helloTime: Duration = .seconds(5),
        typingLastChance: Duration = ShellTyping.lastChance,
        onEvent: @escaping @Sendable (SessionServerEvent) -> Void = { _ in }
    ) {
        self.titleSettle = titleSettle
        self.titleInterval = titleInterval
        self.directoryInterval = directoryInterval
        self.helloTime = helloTime
        self.typingLastChance = typingLastChance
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
        guard unGreeted.count < Self.unGreetedAtMost else {
            log.error("A connection was not served: too many have not said hello")
            transport.close()

            return
        }

        connectionCount += 1

        let number = connectionCount

        unGreeted[number] = transport
        transport.send(WireFrame.encoded(SessionEvent.hello(hello).frames))

        let deadline = Task { [weak self, helloTime] in
            try? await Task.sleep(for: helloTime)

            if !Task.isCancelled {
                await self?.giveUp(unGreeted: number)
            }
        }

        let close = await readRequests(of: number, from: transport)

        deadline.cancel()

        // One that never said `hello`, or that was refused at it, was nobody yet.
        // With no window there, it counts as a window that came and went, as any
        // connection did before windows were told from watchers at their `hello`:
        // a session that has no shell yet ends then.
        if let unGreeted = unGreeted.removeValue(forKey: number) {
            end(unGreeted, telling: close)

            if connection == nil {
                onEvent(.windowGone)
            }

            return
        }

        if watchers[number] != nil {
            endWatcher(number, telling: close)

            return
        }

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

    /// Ends a connection that did not say `hello` in time: its reading ends with it.
    func giveUp(unGreeted number: Int) {
        guard let transport = unGreeted[number] else {
            return
        }

        log.error("A connection did not say hello in time, and is ended")
        transport.send(WireFrame.encoded(SessionEvent.closed(WireClose(.helloExpected)).frames))
        transport.close()
    }

    /// Returns once what was sent last to the connection that ended last has left,
    /// the reason it was ended for among it, and what was sent to each watcher. A
    /// process that is about to exit waits for it.
    func drained() async {
        await lastEnded?.drained()

        for watcher in endedWatchers {
            await watcher.drained()
        }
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
    /// - Parameters:
    ///   - close: Why the session ends the connection, or `nil` when the window ended
    ///     it.
    ///   - isReplaced: Whether a window that said `hello` takes its place: the
    ///     session has a window all along, and is not told that one went
    ///     (`SessionLifetime` counts windows, not connections).
    func endConnection(telling close: WireClose?, isReplaced: Bool = false) {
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

        // A window that never said hello was no window to the session. One that did
        // leaves it to the colors in effect, which a watcher told.
        if ended.agreement != nil {
            session.windowDisconnected()

            if !isReplaced {
                takeWatcherColors()
            }
        }

        ended.transport.close()

        if !isReplaced {
            tellWatchersOfTheWindow()
            onEvent(.windowGone)
        }
    }

    /// Sends what the session tells to the window that is connected, if one is.
    func send(_ event: SessionEvent) {
        connection?.transport.send(WireFrame.encoded(event.frames))
    }
}
