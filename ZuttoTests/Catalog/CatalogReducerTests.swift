//
//  CatalogReducerTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

struct CatalogReducerTests {
    private static let seed = UUID(uuidString: "11111111-2222-4333-8444-555555555555") ?? UUID()
    private static let workspace = CatalogSamples.workspaceID
    private static let other = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7083"

    /// A catalog of this Mac that follows the samples' catalog at a revision.
    private static func following(revision: Int = 4, pending: [Int: CatalogRequest] = [:], asked: Int = 2) -> CatalogState {
        var known = MachineCatalog(phase: .ready, mirror: CatalogSamples.catalog(revision: revision))

        known.pending = pending
        known.asked = asked
        known.seed = seed
        known.build = .tests

        return CatalogState(machines: [.thisMac: known])
    }

    @Test func beginningConnectsToTheAgentOnce() {
        var catalog = CatalogState()

        #expect(beginCatalog(of: .thisMac, in: &catalog) == [.connect(.thisMac)])
        #expect(catalog.machines[.thisMac] == MachineCatalog())
        #expect(beginCatalog(of: .thisMac, in: &catalog) == [])
    }

    @Test func aFirstConnectionSubscribesForASnapshot() {
        var catalog = CatalogState(machines: [.thisMac: MachineCatalog()])

        expect(.connected(.thisMac, seed: Self.seed, build: .tests), on: &catalog, changes: CatalogChanges(effects: [.send(.thisMac, .subscribe(id: 1, since: 0))])) {
            $0.machines[.thisMac]?.seed = Self.seed
            $0.machines[.thisMac]?.build = .tests
            $0.machines[.thisMac]?.greeting = AgentGreeting()
            $0.machines[.thisMac]?.asked = 1
            $0.machines[.thisMac]?.subscription = 1
            $0.machines[.thisMac]?.awaitsSnapshot = true
        }
    }

    /// The window keeps what it asked: after a hand-over it subscribes from its
    /// revision and asks again, with the same ids, in their order.
    @Test func aConnectionAfterAHandOverSubscribesAndAsksAgainWhatWasNotAnswered() {
        let create = CatalogRequest.create(id: 1, session: Self.other, in: Self.workspace)
        let close = CatalogRequest.close(id: 2, workspace: Self.workspace)
        var catalog = Self.following(revision: 4, pending: [2: close, 1: create])
        let subscribe = CatalogRequest.subscribe(id: 3, since: 4, catalog: CatalogSamples.catalogID)

        expect(.connected(.thisMac, seed: UUID(), build: .tests), on: &catalog, changes: CatalogChanges(effects: [
            .send(.thisMac, subscribe), .send(.thisMac, create), .send(.thisMac, close),
        ])) {
            $0.machines[.thisMac]?.greeting = AgentGreeting()
            $0.machines[.thisMac]?.asked = 3
            $0.machines[.thisMac]?.subscription = 3
        }
    }

    @Test func aSnapshotReplacesTheMirror() {
        var catalog = CatalogState(machines: [.thisMac: MachineCatalog(subscription: 1, awaitsSnapshot: true)])

        expect(.told(.thisMac, .snapshot(CatalogSamples.catalog(revision: 7))), on: &catalog, changes: CatalogChanges(changed: .thisMac)) {
            $0.machines[.thisMac]?.mirror = CatalogSamples.catalog(revision: 7)
            $0.machines[.thisMac]?.awaitsSnapshot = false
        }
    }

    /// Another Zutto moves a workspace to the other side of a folder: the workspaces have
    /// the order they had, and the folders too, and what is shown is not the same.
    @Test func aWorkspaceThatOnlyPassesAFolderIsAChange() throws {
        let window = CatalogWindowSamples.mirrored(CatalogWindowSamples.withFolders())
        var catalog = window.catalog
        var agent = CatalogWindowSamples.withFolders()
        let lab = CatalogRequest.move(id: 1, workspace: CatalogWindowSamples.labID, to: 2)
        let event = try #require(agent.apply(lab, socketFolder: "").events.first)
        let before = try #require(catalog.machines[.thisMac]?.view)

        #expect(event.event == CatalogEvent.workspaceMovedWord)
        #expect(agent.workspaces == before.workspaces)
        #expect(agent.folders == before.folders)

        expect(.told(.thisMac, event), on: &catalog, changes: CatalogChanges(changed: .thisMac)) {
            $0.machines[.thisMac]?.mirror = agent
        }
    }

    @Test func theAnswerToSubscribeMakesTheMachineReadyAndAFirstWorkspaceDue() {
        var catalog = CatalogState(machines: [.thisMac: MachineCatalog(mirror: CatalogSamples.catalog(revision: 7), subscription: 1)])

        expect(.replied(.thisMac, .done(id: 1, revision: 7)), on: &catalog, changes: CatalogChanges(turnedReady: .thisMac)) {
            $0.machines[.thisMac]?.phase = .ready
            $0.machines[.thisMac]?.subscription = nil
            $0.machines[.thisMac]?.firstWorkspaceDue = true
        }
    }

    @Test func theAnswerToSubscribeAfterAHandOverChangesNothingButTheSubscription() {
        var catalog = Self.following()

        catalog.machines[.thisMac]?.subscription = 3

        expect(.replied(.thisMac, .done(id: 3, revision: 4)), on: &catalog) {
            $0.machines[.thisMac]?.subscription = nil
        }
    }

    @Test func anEventIsFollowed() {
        var catalog = Self.following(revision: 4)
        let other = CatalogWorkspace(id: "0C1D2E3F-4A5B-4C6D-8E9F-A0B1C2D3E4F6", number: 4)
        let added = CatalogEvent.workspace(CatalogEvent.workspaceAddedWord, other, at: 1, revision: 5)

        expect(.told(.thisMac, added), on: &catalog, changes: CatalogChanges(changed: .thisMac)) {
            $0.machines[.thisMac]?.mirror?.revision = 5
            $0.machines[.thisMac]?.mirror?.items.append(.workspace(other))
        }
    }

    /// A change to the folders alone is a change to what the window shows.
    @Test func aFolderEventIsFollowedAndShown() {
        var catalog = Self.following(revision: 4)
        let added = CatalogEvent.folder(CatalogEvent.folderAddedWord, CatalogSamples.folder, at: 0, revision: 5)

        expect(.told(.thisMac, added), on: &catalog, changes: CatalogChanges(changed: .thisMac)) {
            $0.machines[.thisMac]?.mirror?.revision = 5
            $0.machines[.thisMac]?.mirror?.items.insert(.folder(CatalogSamples.folder), at: 0)
        }
    }

    @Test func anEventWithoutARevisionChangesNothingShown() {
        var catalog = Self.following()

        expect(.told(.thisMac, .status([:])), on: &catalog)
    }

    @Test func aGapInTheRevisionsSubscribesAgainFromZero() {
        var catalog = Self.following(revision: 4)
        let closed = CatalogEvent.workspace(CatalogEvent.workspaceClosedWord, CatalogSamples.workspace, revision: 6)

        expect(.told(.thisMac, closed), on: &catalog, changes: CatalogChanges(effects: [.send(.thisMac, .subscribe(id: 3, since: 0))])) {
            $0.machines[.thisMac]?.asked = 3
            $0.machines[.thisMac]?.subscription = 3
            $0.machines[.thisMac]?.awaitsSnapshot = true
        }
    }

    /// Once a snapshot is asked for, what comes before it asks for no other.
    @Test func anEventWhileASnapshotIsAwaitedIsNotFollowedAndAsksForNothing() {
        var catalog = Self.following(revision: 4)

        catalog.machines[.thisMac]?.awaitsSnapshot = true

        let closed = CatalogEvent.workspace(CatalogEvent.workspaceClosedWord, CatalogSamples.workspace, revision: 7)

        expect(.told(.thisMac, closed), on: &catalog)
    }

    @Test func aChangeToASessionTheMirrorDoesNotHaveSubscribesAgainFromZero() {
        var catalog = Self.following(revision: 4)
        var stranger = CatalogSamples.session

        stranger.id = Self.other

        let ended = CatalogEvent.session(CatalogEvent.sessionEndedWord, stranger, revision: 5)

        expect(.told(.thisMac, ended), on: &catalog, changes: CatalogChanges(effects: [.send(.thisMac, .subscribe(id: 3, since: 0))])) {
            $0.machines[.thisMac]?.asked = 3
            $0.machines[.thisMac]?.subscription = 3
            $0.machines[.thisMac]?.awaitsSnapshot = true
        }
    }

    @Test func theReplyToAStartTakesItOffAndAttachesItsSession() {
        let create = CatalogRequest.create(id: 2, session: Self.other, in: Self.workspace)
        var catalog = Self.following(pending: [2: create])

        catalog.machines[.thisMac]?.refusal = "no room"

        expect(.replied(.thisMac, .done(id: 2, revision: 5)), on: &catalog, changes: CatalogChanges(changed: .thisMac, started: [Self.other])) {
            $0.machines[.thisMac]?.pending = [:]
            $0.machines[.thisMac]?.refusal = nil
        }
    }

    @Test func aRefusedChangeSubscribesAgainFromZeroAndSaysWhy() {
        let create = CatalogRequest.create(id: 2, session: Self.other, in: Self.workspace)
        var catalog = Self.following(pending: [2: create])
        let reply = CatalogReply.notApplicable(id: 2, "a catalog has at most 256 sessions")

        expect(.replied(.thisMac, reply), on: &catalog, changes: CatalogChanges(
            effects: [.send(.thisMac, .subscribe(id: 3, since: 0))],
            changed: .thisMac,
            refused: [Self.other]
        )) {
            $0.machines[.thisMac]?.pending = [:]
            $0.machines[.thisMac]?.asked = 3
            $0.machines[.thisMac]?.subscription = 3
            $0.machines[.thisMac]?.awaitsSnapshot = true
            $0.machines[.thisMac]?.refusal = "a catalog has at most 256 sessions"
        }
    }

    @Test func anAgentNotReachedGivesUpWhatWasAskedInItsOrder() {
        let second = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7084"
        let pending: [Int: CatalogRequest] = [
            2: .create(id: 2, session: second, in: Self.workspace),
            1: .create(id: 1, session: Self.other, in: Self.workspace),
        ]
        var catalog = Self.following(pending: pending)

        expect(.unreachable(.thisMac, .connectionEnded), on: &catalog, changes: CatalogChanges(changed: .thisMac, refused: [Self.other, second])) {
            $0.machines[.thisMac]?.phase = .unreachable(.connectionEnded)
            $0.machines[.thisMac]?.pending = [:]
        }
    }

    @Test func retryConnectsToAnAgentThatWasNotReached() {
        var catalog = Self.following()

        catalog.machines[.thisMac]?.phase = .unreachable(.noAnswer)

        expect(.retry(.thisMac), on: &catalog, changes: CatalogChanges(effects: [.connect(.thisMac)], retried: true)) {
            $0.machines[.thisMac]?.phase = .connecting
        }
    }

    @Test func retryChangesNothingWhileTheAgentAnswers() {
        var catalog = Self.following()

        expect(.retry(.thisMac), on: &catalog)
    }

    /// A session is shown elsewhere when the window that shows it names another id
    /// than the one the state was made with, whichever app made it.
    @Test func aWindowOfAnotherIdThanTheStatesShowsASessionElsewhere() {
        var catalog = CatalogState(machines: Self.following().machines, zutto: "another app")
        let own = CatalogEvent.status([:], windows: [CatalogSamples.sessionID: "another app"])
        let other = CatalogEvent.status([:], windows: [CatalogSamples.sessionID: ThisZutto.id])

        #expect(catalog.zutto == "another app")
        #expect(CatalogState().zutto == ThisZutto.id)
        #expect(catalogReduce(catalog: &catalog, action: .told(.thisMac, own)).shownElsewhere.isEmpty)
        #expect(catalogReduce(catalog: &catalog, action: .told(.thisMac, other)).shownElsewhere == [CatalogSamples.sessionID])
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

    /// Two windows on one empty catalog ask for the same first workspace.
    @Test func theFirstWorkspacesIdsComeFromTheCatalogsId() {
        let known = MachineCatalog(mirror: Catalog(id: CatalogSamples.catalogID))
        let again = MachineCatalog(mirror: Catalog(id: CatalogSamples.catalogID), seed: UUID())

        #expect(known.firstIDs?.workspace == again.firstIDs?.workspace)
        #expect(known.firstIDs?.workspace != known.firstIDs?.session)
        #expect(known.firstIDs.map { UUID(uuidString: $0.session) != nil } == true)
    }
}
