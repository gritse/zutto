//
//  SessionClient.swift
//  Hangar
//

import HangarRelay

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
///
/// What the window asks of the session, call by call, is in
/// `SessionClient+Calls.swift`, and how the client gets its connection and loses its
/// session in `SessionClient+Connection.swift`, which is why what those files use here
/// is not private.
final class SessionClient: ShellRelaying {
    let outputs: AsyncStream<RelayOutput>

    let continuation: AsyncStream<RelayOutput>.Continuation

    /// What this side says of itself.
    let hello: WireHello

    /// The features the session has to name in its `hello` for this window to use
    /// it. A session that lacks one is lost as one whose program is too old.
    let requiredFeatures: [String]

    let isOnThisMac: Bool

    /// Whether the window takes the connection up again when it ends without a word:
    /// a Mac's catalog's tab.
    var reconnectsWhenLost = false

    /// This end of the connection to the session, once there is one.
    var transport: (any WireTransport)?

    /// What was sent before there was a connection, in order, the `hello` first.
    var waiting: [[UInt8]] = []

    /// What this and the listener know about the connection: what the session last
    /// said the shell is to the system, whether the window let go, and why the
    /// session is gone when it had not.
    let state = SessionConnectionState()

    /// Whether the window has let go of the session. Nothing is sent after that.
    private(set) var isClosed = false

    /// A client without a connection yet. What it is told waits until it gets one.
    ///
    /// - Parameters:
    ///   - hello: What this side says of itself.
    ///   - requiredFeatures: What the session has to name in its `hello`: what this
    ///     window is about to ask of it that an older session cannot do, as choosing
    ///     its shell itself.
    ///   - isOnThisMac: Whether the session runs on this Mac. Whoever makes the
    ///     client says so: only for a session here is this Mac's system asked about
    ///     the shell's processes.
    init(hello: WireHello = .thisHangar, requiring requiredFeatures: [String] = [], isOnThisMac: Bool) {
        (outputs, continuation) = AsyncStream.makeStream(of: RelayOutput.self)

        self.hello = hello
        self.requiredFeatures = requiredFeatures
        self.isOnThisMac = isOnThisMac

        // Each side says hello first, without waiting for the other's.
        send(.hello(hello))
    }

    /// A client on a connection that is there already.
    ///
    /// - Parameters:
    ///   - transport: This end of the connection to the session.
    ///   - hello: What this side says of itself.
    ///   - isOnThisMac: Whether the session runs on this Mac.
    convenience init(transport: any WireTransport, hello: WireHello = .thisHangar, isOnThisMac: Bool) {
        self.init(hello: hello, isOnThisMac: isOnThisMac)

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
    func send(_ request: WindowRequest) {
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
