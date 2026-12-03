//
//  SessionClientListener.swift
//  Hangar
//

import Foundation
import os

/// Reads what a session sends to its window, off the main actor: it finds the frames in
/// the bytes, decodes them, and hands on what the session told, in order.
///
/// An actor, so that reading and decoding do not run where the window draws. It holds
/// the transport and the outputs' other end, and not the client: when the client is
/// gone, the transport ends, and so does this.
///
/// Both ends of a connection see its end in one place each. On this side it is `run`:
/// however the connection ends, `outputs` ends, and the shell counts as not running.
///
/// It also says whether the end is a loss. A window that let go ended the connection
/// itself, wherever the session was in what it wrote. Any other end is one: the
/// session's process is gone, the session ended the connection, or it sent what cannot
/// be read. The loss is known before `outputs` ends, so whoever reads the end finds it.
actor SessionClientListener {
    private static let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Terminal")

    private let transport: any WireTransport

    /// What this side said of itself.
    private let hello: WireHello

    private let outputs: AsyncStream<RelayOutput>.Continuation

    /// What this and the client know about the connection.
    private let state: SessionConnectionState

    private var reader = WireFrameReader()
    private var decoder: SessionEventDecoder

    init(
        transport: any WireTransport,
        hello: WireHello,
        outputs: AsyncStream<RelayOutput>.Continuation,
        state: SessionConnectionState
    ) {
        self.transport = transport
        self.hello = hello
        self.outputs = outputs
        self.state = state

        decoder = SessionEventDecoder(emulator: hello.emulator)
    }

    /// Reads until the connection ends: the session ends it, the transport ends, or
    /// the session sends what cannot be read. Call it once.
    func run() async {
        let loss = await readEvents()

        // The loss is recorded first, and is none when the window had let go.
        state.connectionEnded(with: loss)
        outputs.finish()

        // Nothing is said to a session that is gone. Over descriptors this is what
        // closes the one that was written to, also when the tab stays open.
        transport.close()
    }

    /// - Returns: Why the session is gone, as far as can be told here. `nil` when the
    ///   connection ended after the window let go.
    private func readEvents() async -> SessionLoss? {
        for await chunk in transport.received {
            do throws(WireError) {
                for frame in try reader.read(chunk) {
                    if let loss = try take(frame) {
                        transport.close()

                        return loss
                    }
                }
            } catch {
                Self.logger.error("The session sent what cannot be read: \(error.message, privacy: .public)")

                // An empty close, as a window that lets go sends it.
                transport.send(WireFrame.encoded(WindowRequest.close.frames))
                transport.close()

                return .connectionLost
            }
        }

        // The transport ended without a word. A window that let go ended it itself,
        // and may have done so in the middle of a frame the session was writing.
        guard !state.windowLetGo else {
            Self.logger.notice("The connection to a tab's session ended")

            return nil
        }

        // Nobody here ended it: the session's process is gone.
        if reader.isBetweenFrames {
            Self.logger.error("The connection to a tab's session was lost")
        } else {
            Self.logger.error("The connection to a tab's session was lost in the middle of a frame")
        }

        return .connectionLost
    }

    /// Takes what one frame says.
    ///
    /// - Returns: Why the connection is over, or `nil` when it goes on.
    private func take(_ frame: WireFrame) throws(WireError) -> SessionLoss? {
        switch try decoder.decode(frame) {
        case .hello(let session):
            return greet(session)

        // Kept for whoever asks, and not handed on: the window asks when it needs it.
        case .output(.processesChanged(let processes)):
            state.report(processes)

        case .output(let output):
            outputs.yield(output)

        case .closed(let close):
            Self.logger.error(
                "The session ended the connection (\(close.reason, privacy: .public)): \(close.message, privacy: .public)"
            )

            return close.reason == WireClose.version ? .otherVersion : .connectionLost

        case nil:
            break
        }

        return nil
    }

    /// Takes the session's `hello`.
    ///
    /// - Returns: `nil` when the two have a version in common, and the loss when
    ///   they have none.
    private func greet(_ session: WireHello) -> SessionLoss? {
        guard let version = hello.agreedVersion(with: session) else {
            Self.logger.error(
                "The session speaks protocol \(session.minVersion) to \(session.version), and the app \(self.hello.minVersion) to \(self.hello.version)"
            )

            return .otherVersion
        }

        Self.logger.notice("The session speaks protocol \(version), with \(session.emulator, privacy: .public)")

        return nil
    }
}
