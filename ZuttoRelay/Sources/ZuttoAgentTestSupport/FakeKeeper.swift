//
//  FakeKeeper.swift
//  ZuttoTests
//

import Foundation
@testable import ZuttoAgent
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// An agent that holds the catalog's lock and answers `hello` on the agent's socket
/// with an order of its own, and then does with `retire` what a test says: never
/// answers it, or lets the lock go and the connection end without an answer, as one
/// that hands over and ends before its answer leaves. Without a socket it holds the
/// lock alone, as one that is starting, or whose socket was deleted. It speaks the
/// versions a test says, this build's or an older agent's, and refuses a `hello`
/// with none in common but the hand-over's, as an agent does.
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

    /// The versions of the catalog's protocol it speaks.
    let speaks: CatalogVersion

    /// The `hello`s it was said, in order.
    private(set) var hellos: [CatalogRequest] = []

    init(place: CatalogPlace, socket: String?, order: AgentOrder, retire: Retire, speaks: CatalogVersion = .current) throws {
        self.speaks = speaks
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

        guard case .line(let line) = await reader.next() else {
            return
        }

        var hello = CatalogReply.hello(build: nil, pid: 1, executable: "/t/Zutto Agent", order: order, catalog: "")
        let asked = DaemonLine.decoded(CatalogRequest.self, from: line)

        hello.catalog = speaks

        if let asked {
            hellos.append(asked)
        }

        let theirs = asked?.version.map { CatalogVersion(version: $0, minVersion: asked?.minVersion ?? $0) }

        // The hand-over's `hello` is answered whatever it speaks, as every agent
        // that knows `retire` does.
        guard let theirs, speaks.spoken(with: theirs) != nil || CatalogVersion.handover.spoken(with: theirs) != nil else {
            hello.status = SessionExitStatus.usage
            hello.message = "no version of the protocol in common"
            transport.send(DaemonLine.encoded(hello))
            transport.close()

            return
        }

        transport.send(DaemonLine.encoded(hello))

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
