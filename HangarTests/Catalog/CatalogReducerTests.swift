//
//  CatalogReducerTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

struct CatalogReducerTests {
    private static let seed = UUID(uuidString: "11111111-2222-4333-8444-555555555555") ?? UUID()
    private static let session = CatalogSamples.sessionID
    private static let workspace = CatalogSamples.workspaceID

    /// A catalog of this Mac that follows the samples' catalog at a revision.
    private static func following(revision: Int = 4, pending: [Int: CatalogRequest] = [:], asked: Int = 2) -> CatalogState {
        var known = MachineCatalog(phase: .ready, mirror: CatalogSamples.catalog(revision: revision))

        known.pending = pending
        known.asked = asked
        known.seed = seed
        known.build = .tests

        return CatalogState(machines: [.thisMac: known])
    }

    @Test func beginningConnectsToTheAgent() {
        var catalog = CatalogState()

        expect(.begin(.thisMac), on: &catalog, effects: [.connect(.thisMac)]) {
            $0.machines[.thisMac] = MachineCatalog()
        }
    }

    @Test func beginningAgainChangesNothing() {
        var catalog = Self.following()

        expect(.begin(.thisMac), on: &catalog)
    }

    @Test func aFirstConnectionSubscribesForASnapshot() {
        var catalog = CatalogState(machines: [.thisMac: MachineCatalog()])

        expect(.connected(.thisMac, seed: Self.seed, build: .tests), on: &catalog, effects: [.send(.thisMac, .subscribe(id: 1, since: 0))]) {
            $0.machines[.thisMac]?.seed = Self.seed
            $0.machines[.thisMac]?.build = .tests
            $0.machines[.thisMac]?.asked = 1
            $0.machines[.thisMac]?.subscription = 1
        }
    }

    @Test func aConnectionAfterAHandOverSubscribesFromTheRevisionItHasAndKeepsItsSeed() {
        var catalog = Self.following(revision: 4)
        let other = UUID()
        let subscribe = CatalogRequest.subscribe(id: 3, since: 4, catalog: CatalogSamples.catalogID)

        expect(.connected(.thisMac, seed: other, build: .tests), on: &catalog, effects: [.send(.thisMac, subscribe)]) {
            $0.machines[.thisMac]?.asked = 3
            $0.machines[.thisMac]?.subscription = 3
        }
    }

    @Test func aSnapshotReplacesTheMirror() {
        var catalog = CatalogState(machines: [.thisMac: MachineCatalog()])

        expect(.told(.thisMac, .snapshot(CatalogSamples.catalog(revision: 7))), on: &catalog, changed: .thisMac) {
            $0.machines[.thisMac]?.mirror = CatalogSamples.catalog(revision: 7)
            $0.machines[.thisMac]?.phase = .ready
        }
    }

    @Test func anEventBeforeTheFirstSnapshotIsNotFollowed() {
        var catalog = CatalogState(machines: [.thisMac: MachineCatalog()])
        let added = CatalogEvent.workspace(CatalogEvent.workspaceAddedWord, CatalogSamples.workspace, at: 0, revision: 1)

        expect(.told(.thisMac, added), on: &catalog)
    }

    @Test func anEventIsFollowed() {
        var catalog = Self.following(revision: 4)
        let other = CatalogWorkspace(id: "0C1D2E3F-4A5B-4C6D-8E9F-A0B1C2D3E4F6", number: 4)
        let added = CatalogEvent.workspace(CatalogEvent.workspaceAddedWord, other, at: 1, revision: 5)

        expect(.told(.thisMac, added), on: &catalog, changed: .thisMac) {
            $0.machines[.thisMac]?.mirror?.revision = 5
            $0.machines[.thisMac]?.mirror?.workspaces.append(other)
        }
    }

    @Test func anEventWithoutARevisionChangesNothingShown() {
        var catalog = Self.following()

        expect(.told(.thisMac, .status([:])), on: &catalog)
    }

    @Test func aGapInTheRevisionsSubscribesAgainFromZero() {
        var catalog = Self.following(revision: 4)
        let closed = CatalogEvent.workspace(CatalogEvent.workspaceClosedWord, CatalogSamples.workspace, revision: 6)

        expect(.told(.thisMac, closed), on: &catalog, effects: [.send(.thisMac, .subscribe(id: 3, since: 0))]) {
            $0.machines[.thisMac]?.asked = 3
            $0.machines[.thisMac]?.subscription = 3
        }
    }

    @Test func aChangeToASessionTheMirrorDoesNotHaveSubscribesAgainFromZero() {
        var catalog = Self.following(revision: 4)
        var stranger = CatalogSamples.session

        stranger.id = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7082"

        let ended = CatalogEvent.session(CatalogEvent.sessionEndedWord, stranger, revision: 5)

        expect(.told(.thisMac, ended), on: &catalog, effects: [.send(.thisMac, .subscribe(id: 3, since: 0))]) {
            $0.machines[.thisMac]?.asked = 3
            $0.machines[.thisMac]?.subscription = 3
        }
    }

    @Test func theReplyToAStartTakesItOffAndAttachesItsSession() {
        let started = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7083"
        let create = CatalogRequest.create(id: 2, session: started, in: Self.workspace)
        var catalog = Self.following(pending: [2: create])

        expect(.replied(.thisMac, .done(id: 2, revision: 5)), on: &catalog, changed: .thisMac, started: [started]) {
            $0.machines[.thisMac]?.pending = [:]
        }
    }

    @Test func aRefusedChangeSubscribesAgainFromZero() {
        let refused = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7083"
        let create = CatalogRequest.create(id: 2, session: refused, in: Self.workspace)
        var catalog = Self.following(pending: [2: create])
        let reply = CatalogReply.notApplicable(id: 2, "a catalog has at most 256 sessions")

        expect(.replied(.thisMac, reply), on: &catalog, effects: [.send(.thisMac, .subscribe(id: 3, since: 0))], changed: .thisMac, refused: [refused]) {
            $0.machines[.thisMac]?.pending = [:]
            $0.machines[.thisMac]?.asked = 3
            $0.machines[.thisMac]?.subscription = 3
        }
    }

    @Test func theReplyToSubscribeIsTakenOff() {
        var catalog = Self.following()

        catalog.machines[.thisMac]?.subscription = 2

        expect(.replied(.thisMac, .done(id: 2, revision: 4)), on: &catalog) {
            $0.machines[.thisMac]?.subscription = nil
        }
    }

    @Test func anAgentNotReachedGivesUpWhatWasAsked() {
        let close = CatalogRequest.close(id: 1, workspace: Self.workspace)
        var catalog = Self.following(pending: [1: close])

        expect(.unreachable(.thisMac, message: "no agent"), on: &catalog, changed: .thisMac) {
            $0.machines[.thisMac]?.phase = .unreachable("no agent")
            $0.machines[.thisMac]?.pending = [:]
        }
    }

    @Test func retryConnectsToAnAgentThatWasNotReached() {
        var catalog = Self.following()

        catalog.machines[.thisMac]?.phase = .unreachable("no agent")

        expect(.retry(.thisMac), on: &catalog, effects: [.connect(.thisMac)]) {
            $0.machines[.thisMac]?.phase = .connecting
        }
    }

    @Test func retryChangesNothingWhileTheAgentAnswers() {
        var catalog = Self.following()

        expect(.retry(.thisMac), on: &catalog)
    }

    @Test func theCatalogShownHasTheChangesOnTheirWayLaidOverIt() {
        let create = CatalogRequest.create(id: 1, CatalogWorkspace(id: "0C1D2E3F-4A5B-4C6D-8E9F-A0B1C2D3E4F6", number: 4))
        let close = CatalogRequest.close(id: 2, workspace: Self.workspace)
        let known = Self.following(pending: [1: create, 2: close]).machines[.thisMac]

        #expect(known?.view?.workspaces.map(\.id) == ["0C1D2E3F-4A5B-4C6D-8E9F-A0B1C2D3E4F6"])
        #expect(known?.view?.sessions == [])
    }

    @Test func theIdsMadeFromOneSeedDifferAndAreUUIDs() {
        var known = MachineCatalog()

        known.seed = Self.seed

        let ids = (1...3).compactMap { _ in known.makeID() }

        #expect(Set(ids).count == 3)
        #expect(ids.allSatisfy { UUID(uuidString: $0)?.uuidString == $0 })
    }
}
