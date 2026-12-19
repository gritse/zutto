//
//  AgentConnectionTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Asking the agent that keeps the catalog who it is: with the hand-over's `hello`,
/// pinned to version 1, which every agent answers, also one before 0.1.4 that
/// speaks no version of this app's.
@MainActor
struct AgentConnectionTests {
    @Test(arguments: [CatalogVersion.handover, .current])
    func theKeeperIsAskedWithThePinnedHelloWhateverItSpeaks(speaks: CatalogVersion) async throws {
        let folder = try TemporaryFolder()
        let socket = folder.url.path + "/a"
        let keeper = try FakeKeeper(
            place: CatalogPlace(folder: folder.url.path + "/c"),
            socket: socket,
            order: AgentOrder(number: 6, installed: 1000),
            retire: .neverAnswered,
            speaks: speaks
        )

        defer {
            keeper.close()
        }

        let hello = try await AgentConnection(path: socket, limit: .seconds(30)).hello()

        #expect(hello.agent == 6)
        #expect(hello.installed == 1000)
        #expect(keeper.hellos == [.handoverHello])
    }
}
