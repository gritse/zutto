//
//  HolderWindow.swift
//  ZuttoTests
//

import Synchronization
@testable import ZuttoRelay

/// Plays a window to a session on a connection that is there already, by hand, for a
/// test that cannot name the app's client: it says `hello` at once, sends what the
/// test asks of the session as a window's requests, and reads what the session tells,
/// as the app's client does: the shell's processes, what the session has for the
/// window, and whether the window lost the session.
///
/// A window that goes without `close` ends its connection all the same, as the app's
/// client does: what reads the connection holds the transport, never the window.
nonisolated final class HolderWindow: Sendable {
    /// How the window lost its session, when it had not let go itself.
    enum Loss: Equatable, Sendable {
        /// The session closed the connection, for this reason (`WireClose`).
        case closed(reason: String)

        /// What the session sent cannot be read, or its protocol is not this one's.
        case unreadable

        /// The connection ended without a word.
        case ended
    }

    /// What the window and the reader of its connection know about it.
    private struct State: Sendable {
        var processes: ShellProcesses?
        var loss: Loss?
        var isClosed = false
    }

    /// The state, shared by the window and the reader of its connection.
    private final class Connection: Sendable {
        private let state = Mutex(State())

        func withLock<Result: Sendable>(_ body: (inout sending State) -> sending Result) -> Result {
            state.withLock(body)
        }
    }

    /// What the session has for the window, from the moment it is made; it ends with
    /// the connection, or when the window lets go.
    let outputs: AsyncStream<RelayOutput>

    private let transport: any WireTransport

    private let continuation: AsyncStream<RelayOutput>.Continuation

    private let connection = Connection()

    /// - Parameters:
    ///   - transport: This end of the connection to the session.
    ///   - hello: What this window says of itself.
    init(transport: any WireTransport, hello: WireHello = .current) {
        (outputs, continuation) = AsyncStream.makeStream(of: RelayOutput.self)

        self.transport = transport

        transport.send(WireFrame.encoded(WindowRequest.hello(hello).frames))

        Task { [connection, continuation] in
            await Self.read(transport, hello: hello, into: connection, outputs: continuation)
        }
    }

    deinit {
        transport.close()
    }

    /// The shell's processes, as the session last told them.
    var processes: ShellProcesses? {
        connection.withLock { $0.processes }
    }

    /// How the session was lost, or `nil` while it is not, and after the window let go.
    var loss: Loss? {
        connection.withLock { $0.loss }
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

    func attach() {
        send(.attach)
    }

    /// Tells the session that the window lets go, and ends the connection. `outputs`
    /// ends at once, and what is asked from now on is dropped.
    func close() {
        let wasClosed = connection.withLock { state in
            defer {
                state.isClosed = true
            }

            return state.isClosed
        }

        guard !wasClosed else {
            return
        }

        transport.send(WireFrame.encoded(WindowRequest.close.frames))
        transport.close()
        continuation.finish()
    }

    private func send(_ request: WindowRequest) {
        guard !connection.withLock({ $0.isClosed || $0.loss != nil }) else {
            return
        }

        transport.send(WireFrame.encoded(request.frames))
    }

    /// Reads what the session tells until the connection ends, and says then whether
    /// that was a loss.
    private static func read(
        _ transport: any WireTransport,
        hello: WireHello,
        into connection: Connection,
        outputs: AsyncStream<RelayOutput>.Continuation
    ) async {
        let loss = await events(on: transport, hello: hello, into: connection, outputs: outputs)

        connection.withLock { state in
            if !state.isClosed, state.loss == nil {
                state.loss = loss
            }
        }

        outputs.finish()
        transport.close()
    }

    /// What the session tells, frame by frame, until it closes the connection or the
    /// connection ends: how the session was lost then.
    private static func events(
        on transport: any WireTransport,
        hello: WireHello,
        into connection: Connection,
        outputs: AsyncStream<RelayOutput>.Continuation
    ) async -> Loss {
        var reader = WireFrameReader()
        var decoder = SessionEventDecoder()

        for await chunk in transport.received {
            guard let frames = try? reader.read(chunk) else {
                return .unreadable
            }

            for frame in frames {
                let event: SessionEvent?

                do {
                    event = try decoder.decode(frame)
                } catch {
                    return .unreadable
                }

                switch event {
                case .hello(let session):
                    guard let agreement = hello.agreement(with: session) else {
                        return .unreadable
                    }

                    decoder.agreement = agreement

                case .output(.processesChanged(let processes)):
                    connection.withLock { $0.processes = processes }

                case .output(let output):
                    outputs.yield(output)

                case .closed(let close):
                    return .closed(reason: close.reason)

                case .window, nil:
                    break
                }
            }
        }

        return .ended
    }
}
