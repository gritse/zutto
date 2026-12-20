//
//  CatalogSubscriberEndTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// How a subscriber stops being told, in the test's own process (`ServedCatalog`):
/// when it goes, and when it stops reading.
@Suite(.serialized)
@MainActor
struct CatalogSubscriberEndTests {
    private static func workspace(_ number: Int) -> String {
        "0C1D2E3F-0000-4000-8000-00000000000\(number)"
    }

    private static func create(id: Int, _ number: Int) -> CatalogRequest {
        .create(id: id, CatalogWorkspace(id: workspace(number), number: number))
    }

    /// One that does not read is given up when too much waits for it, and holds
    /// nobody else up.
    @Test func subscriberThatDoesNotReadHoldsNobodyUp() async throws {
        let daemon = try ServedCatalog(limits: CatalogServingLimits(helloTime: .seconds(60), sendLimit: 64 << 10))
        let peer = try await daemon.peer()

        for number in 1...9 {
            _ = await peer.ask(.create(id: number, CatalogWorkspace(id: Self.workspace(number), number: number, name: String(repeating: "n", count: 256))))
        }

        let silent = try SessionSocket.connect(to: daemon.agentSocket)

        defer {
            close(silent)
        }

        let subscribing = "{\"ask\":\"subscribe\",\"id\":1,\"since\":0}\n"

        DescriptorPipes.write(Array(("{\"ask\":\"hello\",\"version\":3}\n" + String(repeating: subscribing, count: 2000)).utf8), to: silent)

        await waitUntil(timeout: .seconds(60)) { daemon.catalog.keeper.subscribers.isEmpty }

        #expect(daemon.catalog.keeper.subscribers.isEmpty)
        #expect(await peer.ask(.ping(id: 10)) == .done(id: 10, revision: 9))

        await daemon.end()
    }

    @Test func subscriberThatLeftIsToldNothingMore() async throws {
        let daemon = try ServedCatalog()
        let gone = try await daemon.peer()
        let peer = try await daemon.peer()

        _ = await gone.ask(.subscribe(id: 1, since: 0))

        gone.close()

        await waitUntil(timeout: .seconds(60)) { daemon.catalog.keeper.subscribers.isEmpty }

        #expect(await peer.ask(Self.create(id: 1, 1))?.status == SessionExitStatus.done)
        #expect(daemon.catalog.keeper.subscribers.isEmpty)

        await daemon.end()
    }
}
