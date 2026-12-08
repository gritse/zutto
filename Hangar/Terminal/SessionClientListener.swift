//
//  SessionClientListener.swift
//  Hangar
//

import Foundation
import os
import HangarRelay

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
/// The end may be a loss. A window that let go ended the connection itself, wherever
/// the session was in what it wrote. Any other end is one: the session's process is
/// gone, the session ended the connection, or it sent what cannot be read. Which of the
/// two it is, is decided by what the listener shares with the client
/// (`SessionConnectionState`), before `outputs` ends, so whoever reads the end finds it.
/// Which loss it is, is decided here, by what ended the connection (`SessionLoss`).
actor SessionClientListener {
    private static let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Terminal")

    private let transport: any WireTransport

    /// What this side said of itself.
    private let hello: WireHello

    /// What the session has to name in its `hello`.
    private let requiredFeatures: [String]

    /// Says what the tab has lost when the connection ends without a word, for
    /// whoever knows more of that end than the bytes say.
    private let silentEnd: (@Sendable (_ greeted: Bool) async -> SessionLoss)?

    private let outputs: AsyncStream<RelayOutput>.Continuation

    /// What this and the client know about the connection.
    private let state: SessionConnectionState

    private var reader = WireFrameReader()
    private var decoder: SessionEventDecoder

    init(
        transport: any WireTransport,
        hello: WireHello,
        requiring requiredFeatures: [String] = [],
        outputs: AsyncStream<RelayOutput>.Continuation,
        state: SessionConnectionState,
        silentEnd: (@Sendable (_ greeted: Bool) async -> SessionLoss)? = nil
    ) {
        self.transport = transport
        self.hello = hello
        self.requiredFeatures = requiredFeatures
        self.outputs = outputs
        self.state = state
        self.silentEnd = silentEnd

        decoder = SessionEventDecoder()
    }

    /// How the reading of a connection came to its end.
    private enum Ending {
        /// Something said so, and the log has it: the session ended the connection,
        /// or sent what cannot be read. The session is lost, in this way.
        case said(SessionLoss)

        /// The transport ended without a word, between two frames or inside one. The
        /// window closed it, or the session's process is gone: which, is not known
        /// where the frames are read. Before the session's `hello`, no session was
        /// there to speak to.
        case silent(insideAFrame: Bool)
    }

    /// Reads until the connection ends: the session ends it, the transport ends, or
    /// the session sends what cannot be read. Call it once.
    func run() async {
        let ending = await readEvents()

        // Whether the end is a loss is decided in one place, where it is known
        // whether the window had let go, and the log says what was decided there.
        // That is settled before the outputs end, so whoever reads their end finds it.
        switch ending {
        case .said(let loss):
            _ = state.connectionEnded(with: loss)

        case .silent(let insideAFrame):
            let loss = await lossAtASilentEnd()

            logSilentEnd(insideAFrame: insideAFrame, loss: state.connectionEnded(with: loss))
        }

        outputs.finish()

        // Nothing is said to a session that is gone. Over descriptors this is what
        // closes the one that was written to, also when the tab stays open.
        transport.close()
    }

    /// What the tab has lost when the connection ended without a word.
    ///
    /// On this Mac the bytes say it all: a session that had said `hello` has ended,
    /// and one that had not was not there. A connection that a program carries can
    /// end for the program's own reasons, and then whoever started the program
    /// says what was lost. It is asked only while the end can be a loss: answering
    /// may take a moment, and a window that let go, or lost its session already,
    /// waits for nothing.
    private func lossAtASilentEnd() async -> SessionLoss {
        let greeted = state.hasSessionHello

        guard let silentEnd, state.isOpen else {
            return greeted ? .sessionEnded : .unreachable
        }

        return await silentEnd(greeted)
    }

    private func readEvents() async -> Ending {
        for await chunk in transport.received {
            do throws(WireError) {
                for frame in try reader.read(chunk) {
                    if let loss = try take(frame) {
                        return .said(loss)
                    }
                }
            } catch {
                Self.logger.error("The session sent what cannot be read: \(error.message, privacy: .public)")

                // An empty close, as a window that lets go sends it.
                transport.send(WireFrame.encoded(WindowRequest.close.frames))

                return .said(.protocolError)
            }
        }

        return .silent(insideAFrame: !reader.isBetweenFrames)
    }

    /// Says how a connection that ended without a word did. A window that let go
    /// ended it itself, and may have done so in the middle of a frame the session
    /// was writing: that is no failure. Otherwise nobody here ended it, and the
    /// session's process is gone.
    private func logSilentEnd(insideAFrame: Bool, loss: SessionLoss?) {
        guard loss != nil, !state.wasToldToEnd else {
            Self.logger.notice("The connection to a tab's session ended")

            return
        }

        // A connection that a program carried ends with that program, as when a
        // machine goes away: whoever started the program has judged it, and says in
        // its own log whether anything is wrong.
        guard silentEnd == nil else {
            Self.logger.notice("The connection to a tab's session ended with what carried it")

            return
        }

        if insideAFrame {
            Self.logger.error("The connection to a tab's session was lost in the middle of a frame")
        } else {
            Self.logger.error("The connection to a tab's session was lost")
        }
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
            logClose(close)

            return Self.loss(for: close.reason)

        // Told to watchers only: a window knows it is there.
        case .window, nil:
            break
        }

        return nil
    }

    /// Says why the session ended the connection. A session that this app told to
    /// end says `terminated`, which is what was asked for. Any other end by the
    /// session, also `terminated` when macOS or the person told it, is one nobody in
    /// this app asked for.
    private func logClose(_ close: WireClose) {
        guard close.reason == WireClose.terminated, state.wasToldToEnd else {
            Self.logger.error(
                "The session ended the connection (\(close.reason, privacy: .public)): \(close.message, privacy: .public)"
            )

            return
        }

        Self.logger.notice("The session ended the connection, as it was told to")
    }

    /// What the tab has lost when the session ends the connection for this reason.
    ///
    /// A reason this build does not know is a newer session's. It says that the
    /// session is there and ended this connection, and not that the session is
    /// gone: so it is no `sessionEnded`, which at a launch would start a second
    /// session beside one that runs. The tab says that its session speaks otherwise,
    /// and stays.
    private static func loss(for reason: String) -> SessionLoss {
        switch reason {
        case WireClose.terminated: .sessionEnded
        case WireClose.malformed: .protocolError
        case WireClose.replaced: .replaced
        default: .otherVersion
        }
    }

    /// Takes the session's `hello`.
    ///
    /// - Returns: `nil` when the two have a version in common, and the loss when
    ///   they have none.
    private func greet(_ session: WireHello) -> SessionLoss? {
        state.sessionSaidHello()

        guard let agreement = hello.agreement(with: session) else {
            Self.logger.error(
                "The session speaks protocol \(session.minVersion) to \(session.version), and the app \(self.hello.minVersion) to \(self.hello.version)"
            )

            return .otherVersion
        }

        // A session that cannot do what this window is about to ask of it is one
        // of an older program. What the window asked meanwhile it could not read,
        // and started nothing for.
        let missing = requiredFeatures.filter { !session.features.contains($0) }

        guard missing.isEmpty else {
            Self.logger.error(
                "The session does not name \(missing.joined(separator: ", "), privacy: .public), which this app needs of it: its program is older"
            )

            return .couldNotStart(.toolTooOld)
        }

        // Worked out once, here: what reads a paint goes by it.
        decoder.agreement = agreement

        Self.logger.notice("The session speaks protocol \(agreement.version), with \(session.emulator, privacy: .public)")

        return nil
    }
}
