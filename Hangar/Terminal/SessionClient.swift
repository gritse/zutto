//
//  SessionClient.swift
//  Hangar
//

/// The session side of a tab as the window has it when the two speak the session
/// protocol: every call becomes frames that are sent to the session, and what the
/// session sends back becomes `outputs`.
///
/// ```
/// RelayedShell ──► SessionClient ──► transport ──► session
///       ▲                                             │
///       └── outputs ◄── SessionClientListener ◄───────┘
/// ```
///
/// A call never waits: it hands its bytes to the transport and returns. What comes
/// back is read and decoded off the main actor (`SessionClientListener`), and arrives
/// here as values.
///
/// The session may be anywhere the transport reaches: a tab's is in a process of its
/// own, and a test's inside the test's process.
///
/// A client can be there before its connection. Starting a session takes a moment: a
/// program is run, and the socket connected to. The tab has its client at once all
/// the same, and what it tells it meanwhile waits, in order, and goes out behind the
/// `hello` when the connection is handed over (`connect`). So nobody above waits for a
/// session to start. Should it not start, the client is told so (`lose`).
///
/// A connection that ends without the window having let go is a loss, which `loss`
/// says once `outputs` ended. A client has one connection in its life: after a loss it
/// stays lost.
final class SessionClient: ShellRelaying {
    let outputs: AsyncStream<RelayOutput>

    private let continuation: AsyncStream<RelayOutput>.Continuation

    /// What this side says of itself.
    private let hello: WireHello

    /// This end of the connection to the session, once there is one.
    private var transport: (any WireTransport)?

    /// What was sent before there was a connection, in order, the `hello` first.
    private var waiting: [[UInt8]] = []

    /// What this and the listener know about the connection: what the session last
    /// said the shell is to the system, whether the window let go, and why the
    /// session is gone when it had not.
    private let state = SessionConnectionState()

    /// Whether the window has let go of the session. Nothing is sent after that.
    private(set) var isClosed = false

    /// A client without a connection yet. What it is told waits until it gets one.
    ///
    /// - Parameter hello: What this side says of itself.
    init(hello: WireHello = .current) {
        (outputs, continuation) = AsyncStream.makeStream(of: RelayOutput.self)

        self.hello = hello

        // Each side says hello first, without waiting for the other's.
        send(.hello(hello))
    }

    /// A client on a connection that is there already.
    ///
    /// - Parameters:
    ///   - transport: This end of the connection to the session.
    ///   - hello: What this side says of itself.
    convenience init(transport: any WireTransport, hello: WireHello = .current) {
        self.init(hello: hello)

        connect(transport)
    }

    deinit {
        // A client that goes without `close` ends its connection all the same, and
        // with it the session's end of it. The session itself runs on.
        state.letGo()

        guard let transport else {
            continuation.finish()

            return
        }

        transport.close()
    }

    var isRunning: Bool {
        state.processes != nil
    }

    var processes: ShellProcesses? {
        state.processes
    }

    var loss: SessionLoss? {
        state.loss
    }

    // MARK: The connection

    /// Hands the client its connection. What it was told meanwhile goes out, in
    /// order, behind its `hello`.
    ///
    /// A client that was closed or lost meanwhile, or has a connection, closes this
    /// one at once: the tab is gone, and a session that was started for it finds
    /// that it has no window and no shell, and ends.
    ///
    /// - Parameter helloTimeout: How long the session has to say `hello`. One that
    ///   took the connection and says nothing in that time is lost, as one that
    ///   cannot be spoken to. Without a time, the client waits for as long as the
    ///   connection lasts.
    func connect(_ transport: any WireTransport, helloTimeout: Duration? = nil) {
        guard !isClosed, self.transport == nil, state.loss == nil else {
            transport.close()

            return
        }

        self.transport = transport

        // The listener holds the transport, the stream's other end and what the two
        // know about the connection, and never this client: one that is dropped ends them.
        let listener = SessionClientListener(transport: transport, hello: hello, outputs: continuation, state: state)

        for bytes in waiting {
            transport.send(bytes)
        }

        waiting = []

        Task {
            await listener.run()
        }

        if let helloTimeout {
            loseUnlessGreeted(within: helloTimeout)
        }
    }

    /// The session is gone, or never came to be, for this reason, and nobody above
    /// let go of it: `outputs` ends, and `loss` says why. The first loss is the one
    /// that counts. On a client that was closed it does nothing.
    func lose(_ loss: SessionLoss) {
        guard !isClosed else {
            return
        }

        // Recorded first: whoever reads the end of the outputs finds it.
        _ = state.connectionEnded(with: loss)

        waiting = []

        // With a connection, its end is the end of the outputs, which the listener
        // sees to. Without one, nobody else ends them.
        guard let transport else {
            continuation.finish()

            return
        }

        transport.close()
    }

    /// Loses the session as one that cannot be spoken to, should it not have said
    /// `hello` in time: a process that is stopped takes a connection and says nothing.
    private func loseUnlessGreeted(within time: Duration) {
        Task { [weak self, state] in
            do {
                try await Task.sleep(for: time)
            } catch {
                return
            }

            guard !state.hasSessionHello else {
                return
            }

            self?.lose(.protocolError)
        }
    }

    // MARK: Calls

    func start(executable: String, environment: [String], name: String, directory: String) {
        send(.start(ShellStart(executable: executable, environment: environment, name: name, directory: directory)))
    }

    func write(_ bytes: ArraySlice<UInt8>) {
        send(.write(Array(bytes)))
    }

    func resize(to size: TerminalSize) {
        send(.resize(size))
    }

    func restyle(_ colors: WindowColors, ifChanged: Bool = false) {
        send(.restyle(colors, ifChanged: ifChanged))
    }

    func attach() {
        send(.attach)
    }

    func detach() {
        send(.detach)
    }

    func show(_ bytes: [UInt8]) {
        send(.show(bytes))
    }

    func clearProgramStatus() {
        send(.clearProgramStatus)
    }

    func giveBack(_ bytes: Int) {
        send(.giveBack(bytes))
    }

    func terminate() {
        send(.terminate)
    }

    /// Tells the session that the window lets go, and ends the connection. What was
    /// sent before still arrives. `outputs` ends at once, and what is called from now
    /// on is dropped. The session and its shell run on: closing a tab is `terminate`
    /// and then `close`, and quitting is `close` alone.
    ///
    /// A client that has no connection yet tells nobody: what waited is dropped.
    func close() {
        guard !isClosed else {
            return
        }

        send(.close)
        isClosed = true

        // Said before the connection ends, so that its end is no loss to whoever
        // reads it: also when it comes in the middle of something the session wrote.
        state.letGo()

        waiting = []
        transport?.close()
        continuation.finish()
    }

    /// Sends one request, all of its frames in one piece, or keeps it for the
    /// connection that is still to come. To a session that is lost nothing is said.
    private func send(_ request: WindowRequest) {
        guard !isClosed, state.loss == nil else {
            return
        }

        let frames = request.frames

        guard !frames.isEmpty else {
            return
        }

        let bytes = WireFrame.encoded(frames)

        guard let transport else {
            waiting.append(bytes)

            return
        }

        transport.send(bytes)
    }
}
