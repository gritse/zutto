//
//  FakeKeeper.swift
//  ZuttoTests
//

import Foundation
@testable import Zutto
@testable import ZuttoAgent
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// An agent that holds the catalog's lock and answers `hello` on the agent's socket
/// with an order of its own, and then does with `retire` what a test says: never
/// answers it, or lets the lock go and the connection end without an answer, as one
/// that hands over and ends before its answer leaves. Without a socket it holds the
/// lock alone, as one that is starting, or whose socket was deleted.
@MainActor
final class FakeKeeper {
    enum Retire {
        case neverAnswered
        case letGoWithoutAnswer
    }

    private let lock: CatalogLock
    private let listener: SessionListener?
    private var serving: Task<Void, Never>?

    /// The connections it keeps open without answering.
    private var held: [DescriptorTransport] = []

    init(place: CatalogPlace, socket: String?, order: AgentOrder, retire: Retire) throws {
        lock = try CatalogLock.take(at: place.lock)
        listener = try socket.map { try SessionListener(path: $0) }

        guard let listener else {
            return
        }

        serving = Task {
            for await _ in listener.readable {
                for descriptor in listener.acceptWaiting() {
                    await self.serve(descriptor, order: order, retire: retire)
                }
            }
        }
    }

    private func serve(_ descriptor: Int32, order: AgentOrder, retire: Retire) async {
        guard let transport = DescriptorTransport(socket: descriptor) else {
            return
        }

        var reader = DaemonLineReader(transport.received)

        guard case .line = await reader.next() else {
            return
        }

        transport.send(DaemonLine.encoded(CatalogReply.hello(build: nil, pid: 1, executable: "/t/Zutto Agent", order: order, catalog: "")))

        guard case .line = await reader.next() else {
            return
        }

        switch retire {
        case .neverAnswered:
            held.append(transport)

        case .letGoWithoutAnswer:
            listener?.close()
            lock.release()
            transport.close()
        }
    }

    func close() {
        serving?.cancel()
        listener?.close()
        lock.release()

        for transport in held {
            transport.close()
        }
    }
}
