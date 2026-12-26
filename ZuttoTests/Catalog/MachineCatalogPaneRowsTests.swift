//
//  MachineCatalogPaneRowsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a machine's catalog has for an app that lists one machine's panes as rows,
/// as the app for iOS does, by the catalog's ids alone and with no window: panes
/// moved to any place of any strip, the number of a new workspace, whether what was
/// given up was made after all, and what the catalog would refuse. The Mac's window
/// calls none of these.
struct MachineCatalogPaneRowsTests {
    private typealias Samples = MachineCatalogSamples

    private static func requests(_ makers: [(Int) -> CatalogRequest], id: Int = 7) -> [CatalogRequest] {
        makers.map { $0(id) }
    }

    private static func session(_ number: Int) -> String {
        Samples.session(number)
    }

    // MARK: Tabs to a place of a strip

    /// Play has 6 and the split of 7, 8 and 9; Work has the split of 1 and 2, and 3;
    /// Deep has 10; Lab has 4 and 5. The list has Work, Play, Deep, Lab. Each `move`
    /// has its index once those before it moved.
    @Test(arguments: [
        // Within the strip a pane takes its split along, each pane with a move of its own.
        ([9], 6, [(7, 0), (8, 1), (9, 2)]),
        ([7], 6, [(7, 0), (8, 1), (9, 2)]),
        ([6], nil, [(6, 3)]),

        // A place before a later pane of a split is the place before the split.
        ([6], 8, []),
        ([6], 9, []),
        ([3], 9, [(3, 1)]),

        // A place before a tab that moves itself is before the next one that stays.
        ([6], 6, []),
        ([8], 9, []),
        ([6, 7], 6, []),
        ([3, 6], 6, [(3, 1), (6, 1)]),

        // From other workspaces, in the list's order, a split by its earliest session.
        ([3], 6, [(3, 0)]),
        ([2], 7, [(1, 1)]),
        ([2], nil, [(1, 4)]),
        ([10, 3, 6], 7, [(3, 1), (6, 1), (10, 2)]),

        // Nothing for a place that is gone, and for what is no tab.
        ([6], 1, []),
        ([6], 77, []),
        ([77], 6, []),
        ([], 6, []),
    ] as [([Int], Int?, [(Int, Int)])])
    func tabsMoveToAPlaceOfPlay(_ moving: [Int], _ anchor: Int?, _ moves: [(Int, Int)]) {
        let known = Samples.ready()
        let made = known.moving(panes: moving.map(Self.session), before: anchor.map(Self.session), into: Samples.play)

        #expect(Self.requests(made) == moves.map { .move(id: 7, workspace: Samples.play, session: Self.session($0.0), to: $0.1) })
    }

    /// What the strips show once the moves are asked, which is what the agent makes
    /// of them: the same code applies them.
    @Test(arguments: [
        ([9], 6, [7, 8, 9, 6]),
        ([3], 9, [6, 3, 7, 8, 9]),
        ([2], 7, [6, 1, 2, 7, 8, 9]),
        ([2], nil, [6, 7, 8, 9, 1, 2]),
        ([10, 3, 6], 7, [3, 6, 10, 7, 8, 9]),
        ([3, 6], 6, [3, 6, 7, 8, 9]),
    ] as [([Int], Int?, [Int])])
    func theStripShowsThemWhereTheyWereDropped(_ moving: [Int], _ anchor: Int?, _ order: [Int]) {
        var known = Samples.ready()

        let asked = known.askForChanges(known.moving(panes: moving.map(Self.session), before: anchor.map(Self.session), into: Samples.play))

        #expect(!asked.isEmpty)
        #expect(Samples.sessions(in: Samples.play, of: known) == order.map(Self.session))

        // The splits are whole, and nothing stands between two panes.
        #expect(known.view?.split(Samples.pair)?.sessions == [1, 2].map(Self.session))
        #expect(known.view?.split(Samples.triple)?.sessions == [7, 8, 9].map(Self.session))

        // Asked again, it is so already.
        #expect(known.askForChanges(known.moving(panes: moving.map(Self.session), before: anchor.map(Self.session), into: Samples.play)).isEmpty)
    }

    @Test func aSplitComesFromAnotherWorkspaceByOneMoveAndLeavesItsOwn() {
        var known = Samples.ready()

        let asked = known.askForChanges(known.moving(panes: [Self.session(9), Self.session(1)], before: Self.session(10), into: Samples.deep))

        #expect(asked == [
            .move(id: 1, workspace: Samples.deep, session: Self.session(1), to: 0),
            .move(id: 2, workspace: Samples.deep, session: Self.session(7), to: 2),
        ])
        #expect(Samples.sessions(in: Samples.deep, of: known) == [1, 2, 7, 8, 9, 10].map(Self.session))
        #expect(Samples.sessions(in: Samples.work, of: known) == [Self.session(3)])
        #expect(Samples.sessions(in: Samples.play, of: known) == [Self.session(6)])
    }

    @Test func nothingIsAskedForAWorkspaceThatIsGoneOrBeforeTheFirstSnapshot() {
        let known = Samples.ready()

        #expect(known.moving(panes: [Self.session(6)], before: nil, into: Samples.workspace(77)).isEmpty)
        #expect(MachineCatalog().moving(panes: [Self.session(6)], before: nil, into: Samples.play).isEmpty)
    }

    /// A session whose id is no UUID is no tab: it is neither moved nor a place, and
    /// the indices count it all the same, as the agent's do.
    @Test func aSessionWhoseIdIsNoUUIDIsPassedOver() {
        var catalog = Samples.catalog()
        let odd = "not-a-uuid"

        catalog.sessions.insert(CatalogSession(id: odd, socket: "", workspace: Samples.play), at: 5)

        let known = Samples.ready(catalog)

        #expect(Samples.sessions(in: Samples.play, of: known) == [odd] + [6, 7, 8, 9].map(Self.session))
        #expect(known.moving(panes: [odd], before: nil, into: Samples.play).isEmpty)
        #expect(known.moving(panes: [Self.session(6)], before: odd, into: Samples.play).isEmpty)
        #expect(Self.requests(known.moving(panes: [Self.session(9)], before: Self.session(6), into: Samples.play)) == [
            .move(id: 7, workspace: Samples.play, session: Self.session(7), to: 1),
            .move(id: 7, workspace: Samples.play, session: Self.session(8), to: 2),
            .move(id: 7, workspace: Samples.play, session: Self.session(9), to: 3),
        ])
    }

    // MARK: A new workspace's number

    @Test func theNextWorkspaceTakesTheLowestNumberNoneHas() {
        var known = Samples.ready()

        // The catalog has 1, 2, 3 and 4.
        #expect(known.freeWorkspaceNumber == 5)

        // One that is asked for and not answered has its number already.
        _ = known.askForWorkspace(Samples.workspace(90), number: known.freeWorkspaceNumber, withTab: Samples.session(90))

        #expect(known.freeWorkspaceNumber == 6)

        // A number that is free again is taken first.
        _ = known.askToClose(workspace: Samples.lab)

        #expect(known.freeWorkspaceNumber == 2)
        #expect(MachineCatalog().freeWorkspaceNumber == 1)
    }

    // MARK: What was given up

    /// The agent told this catalog, after it made these requests or not.
    private static func told(making requests: [CatalogRequest] = []) -> MachineCatalog {
        var catalog = Samples.catalog()

        for request in requests {
            _ = catalog.apply(request, socketFolder: CatalogSamples.socketFolder)
        }

        return Samples.ready(catalog)
    }

    @Test(arguments: [
        CatalogRequest.create(id: 3, session: MachineCatalogSamples.session(90), in: MachineCatalogSamples.work),
        .rename(id: 3, workspace: MachineCatalogSamples.work, session: MachineCatalogSamples.session(3), to: "deploy"),
        .move(id: 3, workspace: MachineCatalogSamples.play, session: MachineCatalogSamples.session(6), to: 3),
        .close(id: 3, workspace: MachineCatalogSamples.work, session: MachineCatalogSamples.session(3)),
        .close(id: 3, workspace: MachineCatalogSamples.lab),
        .restart(id: 3, session: MachineCatalogSamples.session(5)),
    ])
    func whatWasGivenUpIsDoneOnlyWhenTheAgentToldIt(_ request: CatalogRequest) {
        #expect(!Self.told().isDone([request]))
        #expect(Self.told(making: [request]).isDone([request]))
    }

    /// `Catalog.apply` hands back no events for a request it refuses, as for one
    /// that is made already: a refused one is not done.
    @Test func whatTheAgentWouldRefuseIsNotDone() {
        let gone = Samples.workspace(77)
        let known = Self.told()

        #expect(!known.isDone([.create(id: 3, session: Samples.session(90), in: gone)]))
        #expect(!known.isDone([.rename(id: 3, workspace: Samples.work, session: Samples.session(77), to: "x")]))
        #expect(!known.isDone([.restart(id: 3, session: Samples.session(77))]))

        // What is gone is closed, and what runs is started.
        #expect(known.isDone([.close(id: 3, workspace: Samples.work, session: Samples.session(77))]))
        #expect(known.isDone([.close(id: 3, workspace: gone, onlyIfEmpty: true)]))
        #expect(known.isDone([.restart(id: 3, session: Samples.session(4))]))
    }

    /// Each `move` of several has its index once those before it moved: held alone
    /// against a catalog that has them all, the first one would move what is in its
    /// place.
    @Test func severalMovesAreHeldAgainstTheCatalogTogether() {
        let moves: [CatalogRequest] = [
            .move(id: 1, workspace: Samples.play, session: Self.session(6), to: 3),
            .move(id: 2, workspace: Samples.play, session: Self.session(7), to: 3),
        ]

        let known = Self.told(making: moves)

        #expect(Samples.sessions(in: Samples.play, of: known) == [8, 9, 6, 7].map(Self.session))
        #expect(known.isDone(moves))
        #expect(!known.isDone([moves[0]]))
        #expect(!Self.told(making: [moves[0]]).isDone(moves))
    }

    /// A workspace closed tab by tab and then only if it is empty: when another
    /// Zutto put a tab into it meanwhile, the closing is done with the workspace
    /// still there, and not done while a tab that was to close is.
    @Test func aWorkspaceClosedTabByTabIsDoneWhenItsTabsAreGone() {
        let closing: [CatalogRequest] = [
            .close(id: 1, workspace: Samples.lab, session: Self.session(4)),
            .close(id: 2, workspace: Samples.lab, session: Self.session(5)),
            .close(id: 3, workspace: Samples.lab, onlyIfEmpty: true),
        ]

        let another = CatalogRequest.create(id: 9, session: Samples.session(90), in: Samples.lab)

        #expect(Self.told(making: closing).isDone(closing))
        #expect(Self.told(making: [another] + closing).isDone(closing))
        #expect(!Self.told(making: [closing[0]]).isDone(closing))
        #expect(!Self.told(making: Array(closing.prefix(2))).isDone(closing))
    }

    @Test func nothingIsDoneBeforeTheFirstSnapshot() {
        #expect(!MachineCatalog().isDone([]))
        #expect(Self.told().isDone([]))
    }

    /// What an agent told is its catalog as it is now once it answered `subscribe`
    /// with no snapshot awaited: not while it is being connected to, not after a
    /// change it refused, until the snapshot it is asked for then came and its
    /// `subscribe` was answered.
    @Test func theCatalogIsKnownOnceTheAgentAnsweredSubscribe() {
        let machine = CatalogMachine.machine("attic")
        var catalog = CatalogState(machines: [machine: MachineCatalog()], zutto: "this run")

        func known() -> Bool {
            catalog.machines[machine]?.isCatalogKnown == true
        }

        catalogReduce(catalog: &catalog, action: .connected(machine, seed: CatalogWindowSamples.seed, build: .tests))

        #expect(!known())

        catalogReduce(catalog: &catalog, action: .told(machine, .snapshot(Samples.catalog())))

        #expect(!known())

        catalogReduce(catalog: &catalog, action: .replied(machine, .done(id: 1, revision: 7)))

        #expect(known())

        // A change the agent refuses has the window subscribe from 0.
        let asked = catalog.machines[machine]?.askForTab(Samples.session(90), in: Samples.work)

        #expect(known())

        catalogReduce(catalog: &catalog, action: .replied(machine, .notApplicable(id: asked?.id, "no room")))

        #expect(!known())

        catalogReduce(catalog: &catalog, action: .told(machine, .snapshot(Samples.catalog())))

        #expect(!known())

        catalogReduce(catalog: &catalog, action: .replied(machine, .done(id: 3, revision: 7)))

        #expect(known())

        // Not reached: what it told may be behind.
        catalogReduce(catalog: &catalog, action: .unreachable(machine, .noReply))

        #expect(!known())
        #expect(!MachineCatalog().isCatalogKnown)
    }

    // MARK: What the catalog would refuse

    /// `askForChanges` leaves out what the catalog would refuse, as what changes
    /// nothing, without a word: the words are asked for apart, and are those the
    /// agent would answer with.
    @Test func whatTheCatalogWouldRefuseIsSaidInItsWords() {
        var known = Samples.ready()

        let intoItself = known.moving(items: [Samples.infra], before: nil, inFolder: Samples.dns)
        let gone = MachineCatalog.renaming(session: Samples.session(77), in: Samples.work, to: "late")
        let fine = MachineCatalog.renaming(session: Samples.session(3), in: Samples.work, to: "deploy")

        #expect(known.wordsRefusing(intoItself)?.isEmpty == false)
        #expect(known.wordsRefusing(gone) == "no session \(Samples.session(77))")
        #expect(known.wordsRefusing(fine) == nil)
        #expect(known.wordsRefusing(fine + gone) == "no session \(Samples.session(77))")
        #expect(known.wordsRefusing([]) == nil)
        #expect(MachineCatalog().wordsRefusing(gone) == nil)

        // Neither is asked, and what it is asked for is.
        #expect(known.askForChanges(intoItself).isEmpty)
        #expect(known.askForChanges(gone).isEmpty)
        #expect(known.askForChanges(fine).count == 1)

        // An agent that refuses without words is quoted by its status, here and
        // where its reply is taken, in the one wording there is of it, which an app
        // that cleaned the words away says too.
        #expect(MachineCatalog.words(refusing: CatalogReply(id: 4, status: 70)) == "status 70")
        #expect(MachineCatalog.words(refusing: .notApplicable(id: 4, "no room")) == "no room")
        #expect(MachineCatalog.words(refusingWith: 70) == "status 70")
        #expect(MachineCatalog.words(refusingWith: nil) == "status 0")
    }
}
