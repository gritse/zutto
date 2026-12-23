//
//  WirePeer.swift
//  ZuttoTests
//

import Synchronization
@testable import ZuttoProtocol
@testable import ZuttoRelay

/// Plays one end of the session protocol by hand, for a test of the other end: it
/// sends what the test tells it to, and keeps every frame that arrives.
nonisolated final class WirePeer: Sendable {
    private let end: any WireTransport

    private let arrived = Mutex<[WireFrame]>([])
    private let ended = Mutex(false)

    /// - Parameter end: This peer's end of the connection.
    init(_ end: any WireTransport) {
        self.end = end

        Task {
            var reader = WireFrameReader()

            for await chunk in end.received {
                let frames = (try? reader.read(chunk)) ?? []

                self.arrived.withLock { $0 += frames }
            }

            self.ended.withLock { $0 = true }
        }
    }

    /// Every frame that arrived so far, in order.
    var frames: [WireFrame] {
        arrived.withLock { $0 }
    }

    /// How many frames arrived so far. A test that waits for a number of frames asks
    /// this, over and over, and not for the frames themselves.
    var frameCount: Int {
        arrived.withLock { $0.count }
    }

    /// Whether the connection is over: nothing more arrives.
    var hasEnded: Bool {
        ended.withLock { $0 }
    }

    /// What arrived, read as a window reads what a session sent.
    func events(emulator: String = EmulatorIdentity.current) throws -> [SessionEvent] {
        try frames.events(emulator: emulator)
    }

    /// What arrived, read as a session reads what a window sent.
    func requests() throws -> [WindowRequest] {
        try frames.requests()
    }

    /// Sends what a window asks for, when this plays the window.
    func send(_ request: WindowRequest) {
        send(request.frames)
    }

    /// Sends what a session tells, when this plays the session.
    func tell(_ event: SessionEvent) {
        send(event.frames)
    }

    func send(_ frames: [WireFrame]) {
        end.send(WireFrame.encoded(frames))
    }

    /// Sends bytes as they are, which need not be frames.
    func send(bytes: [UInt8]) {
        end.send(bytes)
    }

    func close() {
        end.close()
    }
}
