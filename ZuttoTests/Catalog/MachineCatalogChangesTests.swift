//
//  MachineCatalogChangesTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a machine's catalog says a name and a move are, by the catalog's ids alone
/// and with no window, each request whole, and which of them `askForChanges` asks.
/// What no window hands in is here too: a later pane of a split, a session that is in
/// the target already, an order other than the list's, an anchor from elsewhere.
struct MachineCatalogChangesTests {
    private typealias Samples = MachineCatalogSamples

    /// The requests of a change as they would be asked under one number.
    private static func requests(_ makers: [(Int) -> CatalogRequest], id: Int = 7) -> [CatalogRequest] {
        makers.map { $0(id) }
    }

    private static func session(_ number: Int) -> String {
        Samples.session(number)
    }

    // MARK: A name

    private static let longName = String(repeating: "é", count: 200)

    @Test(arguments: [
        (nil, [nil]),
        ("deploy", ["deploy"]),
        ("  deploy \n", ["deploy"]),
        (longName, [String(repeating: "é", count: CatalogLimits.textBytes / 2)]),
        ("", []),
        ("   \t", []),
    ] as [(String?, [String?])])
    func aNameIsCutAndTrimmedAndOneOfBlanksIsNotAsked(_ typed: String?, _ names: [String?]) {
        let workspace = Self.requests(MachineCatalog.renaming(workspace: Samples.work, to: typed))
        let tab = Self.requests(MachineCatalog.renaming(session: Self.session(3), in: Samples.work, to: typed))

        #expect(workspace == names.map { .rename(id: 7, workspace: Samples.work, to: $0) })
        #expect(tab == names.map { .rename(id: 7, workspace: Samples.work, session: Self.session(3), to: $0) })
    }

    @Test func aNameIsAskedShownAndNotAskedASecondTime() {
        var known = Samples.ready()

        let asked = known.askForChanges(MachineCatalog.renaming(session: Self.session(3), in: Samples.work, to: " deploy "))

        #expect(asked == [.rename(id: 1, workspace: Samples.work, session: Self.session(3), to: "deploy")])
        #expect(known.pending == [1: asked[0]])
        #expect(known.view?.session(Self.session(3))?.name == "deploy")

        // The catalog shows it already, with the change on its way laid over it.
        #expect(known.askForChanges(MachineCatalog.renaming(session: Self.session(3), in: Samples.work, to: "deploy")).isEmpty)
        #expect(known.asked == 1)

        // The automatic name again, and a workspace's name.
        #expect(known.askForChanges(MachineCatalog.renaming(session: Self.session(3), in: Samples.work, to: nil)) == [
            .rename(id: 2, workspace: Samples.work, session: Self.session(3), to: nil),
        ])
        #expect(known.askForChanges(MachineCatalog.renaming(workspace: Samples.work, to: "Office")) == [.rename(id: 3, workspace: Samples.work, to: "Office")])
        #expect(known.view?.workspace(Samples.work)?.name == "Office")
        #expect(known.askForChanges(MachineCatalog.renaming(workspace: Samples.work, to: "Office")).isEmpty)
    }

    // MARK: Tabs within their workspace

    /// Play has 6, 7, 8 and 9. Each `move` has its index once those before it moved.
    @Test(arguments: [
        ([9], 6, [(9, 0)]),
        ([6], nil, [(6, 3)]),
        ([6, 7], 9, [(6, 2), (7, 2)]),
        ([7, 6], 9, [(6, 2), (7, 2)]),
        ([8, 9], 6, [(8, 0), (9, 1)]),
        ([9, 1, 77], 6, [(9, 0)]),
        ([6], 77, [(6, 3)]),
        ([6], 1, [(6, 3)]),
        ([7], 7, [(7, 3)]),
        ([6], 7, []),
        ([9], nil, []),
        ([8, 9], nil, []),
        ([1], 6, []),
        ([], 6, []),
    ] as [([Int], Int?, [(Int, Int)])])
    func tabsMoveBeforeAnotherOfTheirWorkspace(_ moving: [Int], _ anchor: Int?, _ moves: [(Int, Int)]) {
        let known = Samples.ready()
        let made = known.moving(sessions: moving.map(Self.session), before: anchor.map(Self.session), in: Samples.play)

        #expect(Self.requests(made) == moves.map { .move(id: 7, workspace: Samples.play, session: Self.session($0.0), to: $0.1) })
    }

    @Test func tabsMovedInTheirStripAreAskedAndShown() {
        var known = Samples.ready()

        let asked = known.askForChanges(known.moving(sessions: [Self.session(6), Self.session(7)], before: nil, in: Samples.play))

        #expect(asked == [
            .move(id: 1, workspace: Samples.play, session: Self.session(6), to: 3),
            .move(id: 2, workspace: Samples.play, session: Self.session(7), to: 3),
        ])
        #expect(Samples.sessions(in: Samples.play, of: known) == [8, 9, 6, 7].map(Self.session))

        // The order they have now is asked for no more.
        #expect(known.askForChanges(known.moving(sessions: [Self.session(6), Self.session(7)], before: nil, in: Samples.play)).isEmpty)
    }

    // MARK: Tabs to another workspace

    /// To the end of Lab, which has 4 and 5: from workspace to workspace in the list's
    /// order (Work, Play, Deep), in the strip's order within each, a split whole by
    /// its earliest session, with the next index counting its panes.
    @Test(arguments: [
        ([3], [(3, 2)]),
        ([1], [(1, 2)]),
        ([2], [(1, 2)]),
        ([2, 1], [(1, 2)]),
        ([3, 2], [(1, 2), (3, 4)]),
        ([8], [(7, 2)]),
        ([9, 6], [(6, 2), (7, 3)]),
        ([10, 9, 3], [(3, 2), (7, 3), (10, 6)]),
        ([10, 6, 1], [(1, 2), (6, 4), (10, 5)]),
        ([4], []),
        ([5, 4, 3], [(3, 2)]),
        ([77], []),
        ([], []),
    ] as [([Int], [(Int, Int)])])
    func tabsMoveToTheEndOfAnotherWorkspace(_ moving: [Int], _ moves: [(Int, Int)]) {
        let known = Samples.ready()
        let made = known.moving(sessions: moving.map(Self.session), toEndOf: Samples.lab)

        #expect(Self.requests(made) == moves.map { .move(id: 7, workspace: Samples.lab, session: Self.session($0.0), to: $0.1) })
    }

    @Test func aPaneTakesItsSplitAlongToAnotherWorkspace() {
        var known = Samples.ready()

        let asked = known.askForChanges(known.moving(sessions: [Self.session(9), Self.session(6)], toEndOf: Samples.lab))

        #expect(asked == [
            .move(id: 1, workspace: Samples.lab, session: Self.session(6), to: 2),
            .move(id: 2, workspace: Samples.lab, session: Self.session(7), to: 3),
        ])
        #expect(Samples.sessions(in: Samples.lab, of: known) == [4, 5, 6, 7, 8, 9].map(Self.session))
        #expect(Samples.sessions(in: Samples.play, of: known).isEmpty)
        #expect(known.view?.split(Samples.triple)?.sessions == [7, 8, 9].map(Self.session))
    }

    /// A session whose id is no UUID is no tab, and no request could name it: the
    /// rest of its split is found without it.
    @Test func aSessionWhoseIdIsNoUUIDIsPassedOver() {
        var catalog = Samples.catalog()
        let odd = "not-a-uuid"

        catalog.sessions.insert(CatalogSession(id: odd, socket: "", workspace: Samples.play), at: 6)
        catalog.splits[1] = CatalogSplit(id: Samples.triple, layout: .sample([odd, Self.session(7), Self.session(8)]))

        let known = Samples.ready(catalog)

        let made = known.moving(sessions: [Self.session(8)], toEndOf: Samples.lab)

        #expect(Self.requests(made) == [.move(id: 7, workspace: Samples.lab, session: Self.session(7), to: 2)])
        #expect(Self.requests(known.moving(sessions: [odd], toEndOf: Samples.lab)).isEmpty)
    }

    // MARK: Workspaces and folders

    private static let top = [Samples.work, Samples.infra, Samples.lab, Samples.empty]

    private static func item(_ id: String, into folder: String?, to index: Int) -> CatalogRequest {
        [Samples.infra, Samples.dns, Samples.empty].contains(id)
            ? .move(id: 7, folder: id, into: folder, to: index)
            : .move(id: 7, workspace: id, into: folder, to: index)
    }

    /// The top level has Work, Infra, Lab and Empty; Infra has Play and DNS; DNS has
    /// Deep. Those that are in the place go first, then those from elsewhere, each in
    /// the list's order whatever order they are given in.
    @Test(arguments: [
        ([Samples.lab], nil, Samples.infra, [(Samples.lab, 2)]),
        ([Samples.lab], Samples.play, Samples.infra, [(Samples.lab, 0)]),
        ([Samples.play], Samples.work, nil, [(Samples.play, 0)]),
        ([Samples.play], nil, nil, [(Samples.play, 4)]),
        ([Samples.empty], Samples.work, nil, [(Samples.empty, 0)]),
        ([Samples.dns], nil, nil, [(Samples.dns, 4)]),
        ([Samples.deep, Samples.lab], Samples.work, nil, [(Samples.lab, 0), (Samples.deep, 1)]),
        ([Samples.lab, Samples.deep], Samples.work, nil, [(Samples.lab, 0), (Samples.deep, 1)]),
        ([Samples.empty, Samples.work], nil, Samples.dns, [(Samples.work, 1), (Samples.empty, 2)]),
        ([Samples.lab, Samples.workspace(77)], Samples.work, nil, [(Samples.lab, 0)]),
        ([Samples.work, Samples.lab], Samples.work, nil, [(Samples.work, 0), (Samples.lab, 1)]),
        ([Samples.infra], Samples.infra, nil, []),
        ([Samples.work], Samples.infra, nil, []),
        ([Samples.empty], nil, nil, []),
        ([Samples.lab], Samples.play, nil, []),
        ([Samples.lab], Samples.workspace(77), nil, []),
        ([Samples.lab], nil, Samples.folder(77), []),
        ([Samples.workspace(77)], nil, nil, []),
        ([], Samples.work, nil, []),
    ] as [([String], String?, String?, [(String, Int)])])
    func workspacesAndFoldersMoveToAPlaceOfTheList(_ items: [String], _ before: String?, _ folder: String?, _ moves: [(String, Int)]) {
        let known = Samples.ready()
        let made = known.moving(items: items, before: before, inFolder: folder)

        #expect(Self.requests(made) == moves.map { Self.item($0.0, into: folder, to: $0.1) })
    }

    /// Each `move` names the folder it goes to, empty for the top level, also when
    /// the item is in it already.
    @Test func aMoveNamesWhereItGoes() {
        let known = Samples.ready()
        let within = Self.requests(known.moving(items: [Samples.lab], before: Samples.work, inFolder: nil))
        let into = Self.requests(known.moving(items: [Samples.empty], before: nil, inFolder: Samples.infra))

        #expect(within.map(\.folder) == [""])
        #expect(within.map(\.workspace) == [Samples.lab])
        #expect(into.map(\.folder) == [Samples.empty])
        #expect(into.map(\.parent) == [Samples.infra])
    }

    @Test func itemsMovedInTheListAreAskedAndShown() {
        var known = Samples.ready()

        let asked = known.askForChanges(known.moving(items: [Samples.deep, Samples.lab], before: Samples.work, inFolder: nil))

        #expect(asked == [
            .move(id: 1, workspace: Samples.lab, into: nil, to: 0),
            .move(id: 2, workspace: Samples.deep, into: nil, to: 1),
        ])
        #expect(known.view?.siblings(in: nil).map(\.id) == [Samples.lab, Samples.deep, Samples.work, Samples.infra, Samples.empty])
        #expect(known.view?.siblings(in: Samples.dns).isEmpty == true)
    }

    /// A folder cannot go into itself or into what is in it: the catalog would not
    /// change, so nothing is asked.
    @Test func aMoveTheCatalogWouldNotTakeIsNotAsked() {
        var known = Samples.ready()

        let made = known.moving(items: [Samples.infra], before: nil, inFolder: Samples.dns)

        #expect(Self.requests(made) == [.move(id: 7, folder: Samples.infra, into: Samples.dns, to: 1)])
        #expect(known.askForChanges(made).isEmpty)
        #expect(known.asked == 0)
        #expect(known.pending.isEmpty)
    }

    // MARK: Asking

    /// Keeps the numbers a request's maker was called with.
    private final class Calls {
        var numbers: [Int] = []
    }

    @Test func changesAreNumberedInOrderAndWhatChangesNothingIsLeftOut() {
        var known = Samples.ready(asked: 10)

        let asked = known.askForChanges([
            { .rename(id: $0, workspace: Samples.work, to: "Work") },
            { .rename(id: $0, workspace: Samples.lab, to: "Bench") },
            { .rename(id: $0, workspace: Samples.work, session: Self.session(1), to: "build") },
            { .set(id: $0, workspace: Samples.play, icon: "star") },
            { .rename(id: $0, workspace: Samples.workspace(77), to: "Nowhere") },
        ])

        #expect(asked == [
            .rename(id: 11, workspace: Samples.lab, to: "Bench"),
            .set(id: 12, workspace: Samples.play, icon: "star"),
        ])
        #expect(known.asked == 12)
        #expect(known.pending == [11: asked[0], 12: asked[1]])
        #expect(known.view?.workspace(Samples.lab)?.name == "Bench")
        #expect(known.view?.workspace(Samples.play)?.icon == "star")
    }

    @Test func changesThatTogetherLeaveTheCatalogAsItIsAreNotAsked() {
        var known = Samples.ready(asked: 10)

        let asked = known.askForChanges([
            { .rename(id: $0, workspace: Samples.lab, to: "Bench") },
            { .rename(id: $0, workspace: Samples.lab, to: "Lab") },
        ])

        #expect(asked.isEmpty)
        #expect(known.asked == 10)
        #expect(known.pending.isEmpty)
        #expect(known == Samples.ready(asked: 10))
    }

    @Test func nothingIsAskedBeforeTheFirstSnapshot() {
        var known = MachineCatalog(seed: CatalogWindowSamples.seed)

        #expect(known.askForChanges(MachineCatalog.renaming(workspace: Samples.work, to: "Office")).isEmpty)
        #expect(known.moving(sessions: [Self.session(6)], before: nil, in: Samples.play).isEmpty)
        #expect(known.moving(sessions: [Self.session(6)], toEndOf: Samples.lab).isEmpty)
        #expect(known.moving(items: [Samples.lab], before: nil, inFolder: nil).isEmpty)
        #expect(known == MachineCatalog(seed: CatalogWindowSamples.seed))
    }

    /// A maker only builds its request: it is called with 0 first, to see what the
    /// request would change, and with its number when it is asked.
    @Test func aMakerIsCalledOnceToSeeAndOnceToAsk() {
        var known = Samples.ready(asked: 4)
        let changing = Calls()
        let idle = Calls()

        let asked = known.askForChanges([
            { number in
                changing.numbers.append(number)

                return .rename(id: number, workspace: Samples.lab, to: "Bench")
            },
            { number in
                idle.numbers.append(number)

                return .rename(id: number, workspace: Samples.work, to: "Work")
            },
        ])

        #expect(asked == [.rename(id: 5, workspace: Samples.lab, to: "Bench")])
        #expect(changing.numbers == [0, 5])
        #expect(idle.numbers == [0])
    }
}
