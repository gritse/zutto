//
//  TestDoor.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Network
import Synchronization

/// A free port of 127.0.0.1 at which every connection is noted and closed: when an agent tries
/// to send something, whatever it would say.
nonisolated final class TestDoor: Sendable {
    private let listener: NWListener
    private let noted = Mutex<[ContinuousClock.Instant]>([])

    init() async throws {
        let parameters = NWParameters.tcp

        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)

        listener.newConnectionHandler = { [weak self] connection in
            self?.noted.withLock { $0.append(.now) }
            connection.cancel()
        }

        listener.start(queue: .global())

        while listener.port == nil || listener.port == .any {
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    deinit {
        listener.cancel()
    }

    /// When somebody knocked, in order.
    var knocks: [ContinuousClock.Instant] {
        noted.withLock { $0 }
    }

    /// An agent takes nothing but `https`.
    var messages: URL {
        URL(string: "https://127.0.0.1:\(listener.port?.rawValue ?? 0)/v1/messages")!
    }
}
#endif
