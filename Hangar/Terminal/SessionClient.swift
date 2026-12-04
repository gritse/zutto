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
/// A connection that ends without the window having let go is a loss, which `loss`
/// says once `outputs` ended.
final class SessionClient: ShellRelaying {
    let outputs: AsyncStream<RelayOutput>

    private let transport: any WireTransport
    private let continuation: AsyncStream<RelayOutput>.Continuation

    /// What this and the listener know about the connection: what the session last
    /// said the shell is to the system, whether the window let go, and why the
    /// session is gone when it had not.
    private let state = SessionConnectionState()

    /// Whether the window has let go of the session. Nothing is sent after that.
    private var isClosed = false

    /// - Parameters:
    ///   - transport: This end of the connection to the session.
    ///   - hello: What this side says of itself.
    init(transport: any WireTransport, hello: WireHello = .current) {
        let (outputs, continuation) = AsyncStream.makeStream(of: RelayOutput.self)

        self.outputs = outputs
        self.transport = transport
        self.continuation = continuation

        // The listener holds the transport, the stream's other end and what the two
        // know about the connection, and never this client: one that is dropped ends them.
        let listener = SessionClientListener(transport: transport, hello: hello, outputs: continuation, state: state)

        // Each side says hello first, without waiting for the other's.
        send(.hello(hello))

        Task {
            await listener.run()
        }
    }

    deinit {
        // A client that goes without `close` ends its connection all the same, and
        // with it the session's end, which lets go of the session.
        state.letGo()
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
    /// on is dropped.
    func close() {
        guard !isClosed else {
            return
        }

        send(.close)
        isClosed = true

        // Said before the connection ends, so that its end is no loss to whoever
        // reads it: also when it comes in the middle of something the session wrote.
        state.letGo()

        transport.close()
        continuation.finish()
    }

    /// Sends one request, all of its frames in one piece.
    private func send(_ request: WindowRequest) {
        guard !isClosed else {
            return
        }

        let frames = request.frames

        guard !frames.isEmpty else {
            return
        }

        transport.send(WireFrame.encoded(frames))
    }
}
