//
//  SessionClient.swift
//  Hangar
//

import Synchronization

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
/// The session may be anywhere the transport reaches: inside the app
/// (`SessionClient+InApp.swift`), and later in a process of its own (issue 59).
final class SessionClient: ShellRelaying {
    let outputs: AsyncStream<RelayOutput>

    private let transport: any WireTransport
    private let continuation: AsyncStream<RelayOutput>.Continuation

    /// What the session last said the shell is to the system.
    private let reported = Reported()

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

        // The listener holds the transport, the stream's other end and a way to say
        // what the shell is, and never this client: one that is dropped ends them.
        let listener = SessionClientListener(transport: transport, hello: hello, outputs: continuation) { [reported] processes in
            reported.set(processes)
        }

        // Each side says hello first, without waiting for the other's.
        send(.hello(hello))

        Task {
            await listener.run()
        }
    }

    deinit {
        // A client that goes without `close` ends its connection all the same, and
        // with it the session's end, which lets go of the session.
        transport.close()
    }

    var isRunning: Bool {
        reported.processes != nil
    }

    var processes: ShellProcesses? {
        reported.processes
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

    func restyle(_ colors: WindowColors) {
        send(.restyle(colors))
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

        transport.close()
        continuation.finish()
        reported.set(nil)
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

    /// What the session last said the shell is to the system: written where the
    /// session's frames are read, and read on the main actor.
    private nonisolated final class Reported: Sendable {
        private let last = Mutex<ShellProcesses?>(nil)

        var processes: ShellProcesses? {
            last.withLock { $0 }
        }

        func set(_ processes: ShellProcesses?) {
            last.withLock { $0 = processes }
        }
    }
}
