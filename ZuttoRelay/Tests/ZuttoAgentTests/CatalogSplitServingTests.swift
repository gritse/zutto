//
//  CatalogSplitServingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Splits on the agent's socket, served in the test's own process (`ServedCatalog`):
/// what one Zutto asks is told to another, kept in the file, in a snapshot and in
/// the answer to `list`, and a pane closed leaves its split without an event of
/// its own.
@Suite(.serialized)
@MainActor
struct CatalogSplitServingTests {
    nonisolated private static let workspace = "0C1D2E3F-0000-4000-8000-000000000001"
    nonisolated private static let left = "8F3A1C02-0000-4000-8000-000000000001"
    nonisolated private static let right = "8F3A1C02-0000-4000-8000-000000000002"
    nonisolated private static let split = "5C0D1E2F-0000-4000-8000-000000000001"

    private static let layout = CatalogSplitNode.split(axis: .horizontal, ratio: 0.5, first: .pane(session: left), second: .pane(session: right))

    /// A workspace with two sessions, asked by a peer.
    private func twoSessions(asking peer: CatalogPeer) async {
        _ = await peer.ask(.create(id: 101, CatalogWorkspace(id: Self.workspace, number: 1)))
        _ = await peer.ask(.create(id: 102, session: Self.left, in: Self.workspace))
        _ = await peer.ask(.create(id: 103, session: Self.right, in: Self.workspace))
    }

    @Test func aSplitOneZuttoAsksIsToldToAnotherAndKept() async throws {
        let daemon = try ServedCatalog()
        let asker = try await daemon.peer()
        let other = try await daemon.peer()

        await twoSessions(asking: asker)
        _ = await other.ask(.subscribe(id: 1, since: 0))

        let split = CatalogSplit(id: Self.split, layout: Self.layout)
        let event = CatalogEvent.split(CatalogEvent.splitChangedWord, split, revision: 4)

        #expect(await asker.ask(.split(id: 2, split: Self.split, layout: Self.layout)) == .done(id: 2, revision: 4))

        await waitUntil(timeout: .seconds(60)) { other.events.contains(event) || other.hasEnded }

        #expect(other.events.contains(event))
        #expect(daemon.kept.splits == [split])
        #expect(try CatalogFile(place: daemon.place).read().splits == [split])
        #expect(await asker.ask(.list(id: 3))?.splits == [split])

        let late = try await daemon.peer()

        _ = await late.ask(.subscribe(id: 1, since: 0))

        #expect(late.events.first?.splits == [split])

        await daemon.end()
    }

    /// Ending everything closes every workspace with its sessions, and their splits
    /// go with them.
    @Test func endingEverythingTakesTheSplitsAway() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        await twoSessions(asking: peer)
        _ = await peer.ask(.split(id: 1, split: Self.split, layout: Self.layout))

        #expect(daemon.kept.splits.count == 1)
        #expect(await peer.ask(.end(id: 2, all: true))?.status == SessionExitStatus.done)
        #expect(daemon.kept.splits.isEmpty)
        #expect(daemon.kept.sessions.isEmpty)
        #expect(try CatalogFile(place: daemon.place).read().splits.isEmpty)

        await daemon.end()
    }

    /// The pane's `session_closed` is all that is told; the subscriber works out
    /// that the split is gone, as the agent did.
    @Test func aPaneClosedEndsItsSplitWithNoEventOfItsOwn() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        await twoSessions(asking: peer)
        _ = await peer.ask(.split(id: 1, split: Self.split, layout: Self.layout))

        var followed = daemon.kept

        _ = await peer.ask(.subscribe(id: 2, since: followed.revision, catalog: followed.id))

        let told = peer.events.count

        // What a change tells reaches its asker before the reply.
        #expect(await peer.ask(.close(id: 3, session: Self.right))?.status == SessionExitStatus.done)

        let changes = peer.events.dropFirst(told).filter { $0.revision != nil }

        #expect(changes.map(\.event) == [CatalogEvent.sessionClosedWord])

        for event in changes {
            _ = followed.follow(event)
        }

        #expect(daemon.kept.splits.isEmpty)
        #expect(followed == daemon.kept)

        await daemon.end()
    }
}
