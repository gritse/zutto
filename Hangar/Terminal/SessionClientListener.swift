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
actor SessionClientListener {
    private static let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Terminal")

    private let transport: any WireTransport

    /// What this side said of itself.
    private let hello: WireHello

    private let outputs: AsyncStream<RelayOutput>.Continuation

    /// Takes what the session says the shell is to the system.
    private let report: @Sendable (ShellProcesses?) -> Void

    private var reader = WireFrameReader()
    private var decoder: SessionEventDecoder

    init(
        transport: any WireTransport,
        hello: WireHello,
        outputs: AsyncStream<RelayOutput>.Continuation,
        report: @escaping @Sendable (ShellProcesses?) -> Void
    ) {
        self.transport = transport
        self.hello = hello
        self.outputs = outputs
        self.report = report

        decoder = SessionEventDecoder(emulator: hello.emulator)
    }

    /// Reads until the connection ends: the session ends it, the transport ends, or
    /// the session sends what cannot be read. Call it once.
    func run() async {
        await readEvents()

        report(nil)
        outputs.finish()
    }

    private func readEvents() async {
        for await chunk in transport.received {
            do throws(WireError) {
                for frame in try reader.read(chunk) {
                    guard try take(frame) else {
                        transport.close()

                        return
                    }
                }
            } catch {
                Self.logger.error("The session sent what cannot be read: \(error.message, privacy: .public)")

                // An empty close, as a window that lets go sends it.
                transport.send(WireFrame.encoded(WindowRequest.close.frames))
                transport.close()

                return
            }
        }

        // The transport ended without a word: the window closed it, or it is lost. One
        // that ends inside a frame was cut, which no end of this side's making is.
        guard reader.isBetweenFrames else {
            Self.logger.error("The connection to a tab's session was cut in the middle of a frame")

            return
        }

        Self.logger.notice("The connection to a tab's session ended")
    }

    /// Takes what one frame says.
    ///
    /// - Returns: Whether the connection goes on.
    private func take(_ frame: WireFrame) throws(WireError) -> Bool {
        switch try decoder.decode(frame) {
        case .hello(let session):
            return greet(session)

        // Kept for whoever asks, and not handed on: the window asks when it needs it.
        case .output(.processesChanged(let processes)):
            report(processes)

        case .output(let output):
            outputs.yield(output)

        case .closed(let close):
            Self.logger.error(
                "The session ended the connection (\(close.reason, privacy: .public)): \(close.message, privacy: .public)"
            )

            if close.reason == WireClose.version {
                tellOfAnotherVersion()
            }

            return false

        case nil:
            break
        }

        return true
    }

    /// Takes the session's `hello`.
    ///
    /// - Returns: Whether the two have a version in common.
    private func greet(_ session: WireHello) -> Bool {
        guard let version = hello.agreedVersion(with: session) else {
            Self.logger.error(
                "The session speaks protocol \(session.minVersion) to \(session.version), and the app \(self.hello.minVersion) to \(self.hello.version)"
            )

            tellOfAnotherVersion()

            return false
        }

        Self.logger.notice("The session speaks protocol \(version), with \(session.emulator, privacy: .public)")

        return true
    }

    /// Says in the terminal that the session cannot be spoken to. It goes straight to
    /// the window: what the app shows otherwise passes through the session, which
    /// is the one that cannot be reached.
    private func tellOfAnotherVersion() {
        let message = String(localized: "This tab's session speaks another version of Hangar's session protocol.")

        outputs.yield(.appPrinted(Array("\r\n\(message)\r\n".utf8)))
    }
}
