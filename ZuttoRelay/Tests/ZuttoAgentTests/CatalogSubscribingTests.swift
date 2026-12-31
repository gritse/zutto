//
//  CatalogSubscribingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Subscribing on the agent's socket, in the test's own process (`ServedCatalog`):
/// every subscriber is told every change in the same order, the asker before its
/// reply; one that comes back gets what it missed, or a snapshot.
@Suite(.serialized)
@MainActor
struct CatalogSubscribingTests {
    private static func workspace(_ number: Int) -> String {
        "0C1D2E3F-0000-4000-8000-00000000000\(number)"
    }

    private static func create(id: Int, _ number: Int) -> CatalogRequest {
        .create(id: id, CatalogWorkspace(id: workspace(number), number: number))
    }

    /// The catalog a subscriber has after following what it was told.
    private static func followed(_ events: [CatalogEvent]) -> Catalog? {
        var catalog = Catalog(id: "")

        for event in events {
            guard catalog.follow(event) else {
                return nil
            }
        }

        return catalog
    }

    @Test func twoSubscribersAreToldTheSameChangesInTheSameOrder() async throws {
        let daemon = try ServedCatalog()
        let one = try await daemon.peer()
        let two = try await daemon.peer()

        _ = await one.ask(.subscribe(id: 1, since: 0))
        _ = await two.ask(.subscribe(id: 1, since: 0))
        _ = await one.ask(Self.create(id: 2, 1))
        _ = await two.ask(Self.create(id: 2, 2))
        _ = await one.ask(.rename(id: 3, workspace: Self.workspace(2), to: "Web"))

        await one.waitForEvents(5)
        await two.waitForEvents(5)

        #expect(one.events == two.events)
        #expect(one.events.map(\.revision) == [0, nil, 1, 2, 3])
        #expect(Self.followed(one.events) == daemon.kept)

        await daemon.end()
    }

    /// The asker is told its change before its reply: when it reads the reply, it
    /// has the change.
    @Test func askerIsToldItsChangeBeforeItsReply() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        _ = await peer.ask(.subscribe(id: 1, since: 0))
        _ = await peer.ask(Self.create(id: 2, 1))

        let lines = peer.lines

        #expect(lines.count == 6)
        #expect(lines[4].contains("\"event\":\"workspace_added\""))
        #expect(lines[5] == "{\"id\":2,\"revision\":1,\"status\":0}")

        await daemon.end()
    }

    @Test func subscriberThatComesBackIsToldWhatItMissedThenStatusAndFacts() async throws {
        let daemon = try ServedCatalog()
        let asker = try await daemon.peer()

        for number in 1...3 {
            _ = await asker.ask(Self.create(id: number, number))
        }

        let peer = try await daemon.peer()

        #expect(await peer.ask(.subscribe(id: 1, since: 1, catalog: daemon.kept.id)) == .done(id: 1, revision: 3))
        #expect(peer.events.map(\.event) == [
            CatalogEvent.workspaceAddedWord, CatalogEvent.workspaceAddedWord,
            CatalogEvent.statusWord, CatalogEvent.factsWord,
        ])
        #expect(peer.events.map(\.revision) == [2, 3, nil, nil])
        #expect(Self.unmarked(peer.events[2]) == .status([:]))
        #expect(peer.events[3] == .facts([:]))
        #expect(peer.events.map { $0.mark != nil } == [false, false, true, false])

        await daemon.end()
    }

    @Test func subscriberThatIsUpToDateIsToldOnlyStatusAndFacts() async throws {
        let daemon = try ServedCatalog()
        let peer = try await daemon.peer()

        _ = await peer.ask(Self.create(id: 1, 1))
        _ = await peer.ask(.subscribe(id: 2, since: 1, catalog: daemon.kept.id))

        #expect(peer.events.map(\.event) == [CatalogEvent.statusWord, CatalogEvent.factsWord])

        await daemon.end()
    }

    /// A revision counts the changes of one catalog: another's, or none named, a
    /// revision the agent does not have yet, or one older than the changes it kept
    /// gets the whole catalog.
    @Test(arguments: [
        (since: 1, catalog: "6B1F0000-0000-4000-8000-000000000001"),
        (since: 1, catalog: nil),
        (since: 9, catalog: "kept"),
        (since: 1, catalog: "kept"),
        (since: 0, catalog: "kept"),
    ] as [(since: Int, catalog: String?)])
    func subscriberThatCannotBeToldWhatItMissedGetsASnapshot(since: Int, catalog: String?) async throws {
        let daemon = try ServedCatalog(limits: CatalogServingLimits(helloTime: .seconds(60), replayLength: 2))
        let peer = try await daemon.peer()

        for number in 1...4 {
            _ = await peer.ask(Self.create(id: number, number))
        }

        let named = catalog == "kept" ? daemon.kept.id : catalog

        _ = await peer.ask(.subscribe(id: 5, since: since, catalog: named))

        #expect(peer.events.map(Self.unmarked) == [.snapshot(daemon.kept), .facts([:])])
        #expect(peer.events.map { $0.mark != nil } == [true, false])

        await daemon.end()
    }

    /// The oldest change the agent kept is the first it can replay.
    @Test func subscriberAtTheOldestKeptChangeIsToldWhatItMissed() async throws {
        let daemon = try ServedCatalog(limits: CatalogServingLimits(helloTime: .seconds(60), replayLength: 2))
        let peer = try await daemon.peer()

        for number in 1...4 {
            _ = await peer.ask(Self.create(id: number, number))
        }

        _ = await peer.ask(.subscribe(id: 5, since: 2, catalog: daemon.kept.id))

        #expect(peer.events.map(\.revision) == [3, 4, nil, nil])

        await daemon.end()
    }

    /// An event without its mark, whose text is the agent's own.
    private static func unmarked(_ event: CatalogEvent) -> CatalogEvent {
        var event = event

        event.mark = nil

        return event
    }
}
