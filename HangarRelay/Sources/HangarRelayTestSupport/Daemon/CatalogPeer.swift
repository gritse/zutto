//
//  CatalogPeer.swift
//  HangarTests
//

import Foundation
import Synchronization
import Testing
@testable import HangarRelay

/// Plays a Hangar on the agent's socket by hand, for a test of the agent: it sends
/// requests as lines, and keeps every line that arrives, the replies apart from the
/// events. A line that is an event has `event`; any other is a reply. The
/// connection is closed when the peer goes.
nonisolated final class CatalogPeer: Sendable {
    private let transport: DescriptorTransport
    private let arrived = Mutex<[[UInt8]]>([])
    private let ended = Mutex(false)

    /// Connects to a socket, and keeps what arrives until the connection ends.
    init(socket path: String) throws {
        let descriptor = try SessionSocket.connect(to: path)

        transport = try #require(DescriptorTransport(socket: descriptor))

        Task { [transport, weak self] in
            var reader = DaemonLineReader(transport.received, maxLength: DaemonLineReader.longLength)

            while case .line(let line) = await reader.next() {
                self?.arrived.withLock { $0.append(line) }
            }

            self?.ended.withLock { $0 = true }
        }
    }

    deinit {
        transport.close()
    }

    /// Every line that arrived so far, in order, without its end.
    var lines: [String] {
        arrived.withLock { $0.map { String(decoding: $0, as: UTF8.self) } }
    }

    /// The events that arrived so far, in order.
    var events: [CatalogEvent] {
        arrived.withLock { $0.compactMap { DaemonLine.decoded(CatalogEvent.self, from: $0) } }
    }

    /// The replies that arrived so far, in order.
    var replies: [CatalogReply] {
        arrived.withLock { lines in
            lines.filter { DaemonLine.decoded(CatalogEvent.self, from: $0) == nil }
                .compactMap { DaemonLine.decoded(CatalogReply.self, from: $0) }
        }
    }

    /// Whether the agent closed the connection: nothing more arrives.
    var hasEnded: Bool {
        ended.withLock { $0 }
    }

    func send(_ request: CatalogRequest) {
        transport.send(DaemonLine.encoded(request))
    }

    /// Sends a line as it is, which need not be a request, with its end.
    func send(line: String) {
        transport.send(Array((line + "\n").utf8))
    }

    func close() {
        transport.close()
    }

    /// Sends a request and waits for the reply with its `id`; `nil` when none came
    /// in time.
    @MainActor
    func ask(_ request: CatalogRequest) async -> CatalogReply? {
        send(request)

        await waitUntil(timeout: .seconds(60)) { self.replies.contains { $0.id == request.id } || self.hasEnded }

        return replies.last { $0.id == request.id }
    }

    /// Says `hello` with this build's versions, and waits for the agent's.
    @MainActor
    func hello() async -> CatalogReply? {
        send(.hello())

        await waitUntil(timeout: .seconds(60)) { !self.replies.isEmpty || self.hasEnded }

        return replies.first
    }

    /// Waits until this many events arrived in all.
    @MainActor
    func waitForEvents(_ count: Int) async {
        await waitUntil(timeout: .seconds(60)) { self.events.count >= count || self.hasEnded }
    }
}
