//
//  ListsHeldTests.swift
//  ZuttoEngineTests
//

import Foundation
import Observation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// The lists held as they are while a screen says so, as during a drag: nothing
/// comes, goes or moves in them, everything else goes on, and they are let go by
/// the screen, by a change of the person's own, and by leaving the app. On a played
/// machine whose agent keeps the catalog of `Listing`.
@MainActor
@Suite(.timeLimit(.minutes(2)))
struct ListsHeldTests {
    private let bench = Bench(keychain: [.installation: Golden.installation])

    private static let host = "attic.example"

    private var agent: FakeAgentChannel {
        bench.agents[Self.host].agent
    }

    private static func session(_ number: Int) -> String {
        Listing.id("50", number)
    }

    private static func workspace(_ number: Int) -> String {
        Listing.id("A0", number)
    }

    private func connected() async throws -> (store: ZuttoStore, machine: Machine) {
        for event in Listing.events {
            if event.event == CatalogEvent.snapshotWord {
                var catalog = Catalog(id: "")

                _ = catalog.follow(event)
                agent.catalog = catalog
                agent.statuses = event.statuses ?? [:]
                agent.titles = event.titles ?? [:]
            } else {
                agent.facts = event.facts ?? [:]
            }
        }

        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample(Listing.name, host: Self.host)))
        let machine = try #require(store.machine(id))

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected && machine.items != nil })

        return (store, machine)
    }

    /// Another Zutto asks the machine's agent for changes, and the store has taken
    /// what the agent told of them: a name told behind them shows.
    private func another(_ requests: [CatalogRequest], seenBy store: ZuttoStore) async throws {
        let other = agent.joined()
        let mark = "seen \(UUID().uuidString.prefix(8))"

        _ = try await other.connect()

        for request in requests {
            other.send(request)
        }

        other.send(.rename(id: 99, workspace: Self.workspace(3), to: mark))
        other.disconnect()

        #expect(await eventually { store.workspace(Listing.workspace(3))?.name == mark })
    }

    private nonisolated final class Told: @unchecked Sendable {
        var count = 0
    }

    // MARK: Held

    /// While the lists are held nothing comes, goes or moves in them, whatever
    /// another Zutto does on the machine, and names, signals and counts go on. Let
    /// go, they show what the machine has, each told once.
    @Test func nothingComesGoesOrMovesWhileTheListsAreHeld() async throws {
        let (store, machine) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))
        let attic = try #require(store.workspace(Listing.workspace(2)))
        let build = try #require(store.tab(Listing.tab(1)))
        let notes = try #require(store.tab(Listing.tab(2)))
        let items = try #require(machine.items)
        let workspaces = try #require(machine.workspaces)
        let told = Told()

        withObservationTracking {
            _ = (work.tabs, attic.tabs, machine.items, machine.workspaces)
        } onChange: {
            told.count += 1
        }

        store.holdLists(true)

        #expect(store.state.holdsLists)

        try await another([
            .move(id: 1, workspace: Self.workspace(1), session: Self.session(3), to: 0),
            .close(id: 2, session: Self.session(1)),
            .move(id: 3, workspace: Self.workspace(2), session: Self.session(2), to: 0),
            .create(id: 4, session: Self.session(9), in: Self.workspace(1), name: "theirs"),
            .rename(id: 5, session: Self.session(3), to: "moved"),
            .close(id: 6, workspace: Self.workspace(4)),
            .create(id: 7, CatalogWorkspace(id: Listing.id("A0", 9), number: 9, name: "New")),
        ], seenBy: store)

        // The lists are as they were, with the objects they had.
        #expect(told.count == 0)
        #expect(work.tabs.map(\.id) == [1, 2, 3].map(Listing.tab))
        #expect(attic.tabs.map(\.id) == [4, 5].map(Listing.tab))
        #expect(machine.items == items)
        #expect(machine.workspaces == workspaces)

        // What went is still looked up and says what it said; what came is nowhere
        // yet; a tab that moved says the workspace it was in.
        #expect(store.tab(Listing.tab(1)) === build)
        #expect(build.label == "build")
        #expect(store.tab(Listing.tab(9)) == nil)
        #expect(store.workspace(Listing.workspace(9)) == nil)
        #expect(store.workspace(Listing.workspace(4)) != nil)
        #expect(notes.workspace == work.id)

        // Names and counts go on.
        #expect(store.tab(Listing.tab(3))?.label == "moved")
        #expect(machine.counts.tabs == 5)

        // A tab that came under the hold counts at once, with what its program
        // says, and is news only once it is listed.
        let news = store.tabsWithNews
        let waiting = store.counts[.needsYou]

        agent.happen(.status([Self.session(9): [CatalogProgramStatus(id: "", state: "blocked")]]))

        #expect(await eventually { store.counts[.needsYou] == waiting + 1 })
        #expect(store.tabsWithNews == news)
        #expect(told.count == 0)

        store.holdLists(false)

        // Let go, the lists show what the machine has.
        #expect(!store.state.holdsLists)
        #expect(told.count == 1)
        #expect(work.tabs.map(\.id) == [3, 9].map(Listing.tab))
        #expect(attic.tabs.map(\.id) == [2, 4, 5].map(Listing.tab))
        #expect(notes.workspace == attic.id)
        #expect(store.tab(Listing.tab(1)) == nil)
        #expect(build.label == "build")
        #expect(store.tab(Listing.tab(9))?.label == "theirs")
        #expect(store.workspace(Listing.workspace(4)) == nil)
        #expect(machine.items?.last == store.workspace(Listing.workspace(9)).map(ListItem.workspace))
        #expect(machine.workspaces?.map(\.id) == [1, 2, 3, 9].map(Listing.workspace))
        #expect(machine.counts.tabs == 5)
        #expect(store.tabsWithNews.map(\.id).contains(Listing.tab(9)))
        #expect(store.counts[.needsYou] == waiting + 1)

        // Held and let go with nothing changed meanwhile, nobody is told.
        withObservationTracking {
            _ = (work.tabs, attic.tabs, machine.items, machine.workspaces)
        } onChange: {
            told.count += 1
        }

        store.holdLists(true)
        store.holdLists(false)

        #expect(told.count == 1)
    }

    /// A folder that comes while the lists are held, with a workspace moved into
    /// it, is in the list once they are let go, as the same objects.
    @Test func aFolderThatCameMeanwhileShowsWhenTheListsAreLetGo() async throws {
        let (store, machine) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))
        let folder = Listing.id("F0", 9)

        store.holdLists(true)

        try await another([
            .create(id: 1, folder: CatalogFolder(id: folder, name: "Later")),
            .move(id: 2, workspace: Self.workspace(1), into: folder, to: 0),
        ], seenBy: store)

        #expect(machine.items?.count == 4)

        store.holdLists(false)

        guard case .folder(let later) = try #require(machine.items?.last) else {
            Issue.record("the last item is no folder")

            return
        }

        #expect(later.name == "Later")
        #expect(later.items == [.workspace(work)])
        #expect(machine.items?.count == 5)
    }

    // MARK: Let go

    /// What the person changes themselves is shown at once, with everything that
    /// was held back, and lets the lists go.
    @Test func thePersonsOwnChangeShowsAtOnceAndLetsTheListsGo() async throws {
        let (store, _) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))

        store.holdLists(true)

        try await another([.create(id: 1, session: Self.session(9), in: Self.workspace(1), name: "theirs")], seenBy: store)

        #expect(work.tabs.map(\.id) == [1, 2, 3].map(Listing.tab))

        store.move([Listing.tab(3)], before: Listing.tab(1), in: work.id)

        #expect(work.tabs.map(\.id) == [3, 1, 2, 9].map(Listing.tab))
        #expect(!store.state.holdsLists)

        // A new tab made while they are held is in the list too, and returned.
        store.holdLists(true)

        let id = try #require(store.newTab(in: work.id))

        #expect(work.tabs.last?.id == id)
        #expect(store.tab(id) != nil)
        #expect(!store.state.holdsLists)

        // Putting a notice away is no change to a list, and lets nothing go.
        store.holdLists(true)
        store.failedChanges = nil
        store.rename(Listing.tab(99), to: "gone")

        #expect(!store.state.holdsLists)

        store.holdLists(true)
        store.failedChanges = nil

        #expect(store.state.holdsLists)
        #expect(store.failedChanges == nil)
    }

    /// "To the end" under a hold is the end the person sees: behind the last thing
    /// that is shown there, and so before what came behind it meanwhile. Without a
    /// hold it is the machine's end.
    @Test func theEndUnderAHoldIsTheEndThatIsShown() async throws {
        let (store, machine) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))
        let workspace = CatalogWorkspace(id: Listing.id("A0", 9), number: 9, name: "New")

        store.holdLists(true)

        try await another([
            .create(id: 1, session: Self.session(9), in: Self.workspace(1), name: "theirs"),
            .create(id: 2, workspace),
        ], seenBy: store)

        #expect(work.tabs.map(\.id) == [1, 2, 3].map(Listing.tab))

        // A tab to the end of what is shown: before the tab that came.
        store.move([Listing.tab(1)], before: nil, in: work.id)

        #expect(work.tabs.map(\.id) == [2, 3, 1, 9].map(Listing.tab))
        #expect(await eventually { agent.catalog?.sessions(in: Self.workspace(1)).map(\.id) == [2, 3, 1, 9].map(Self.session) })
        #expect(store.failedChanges == nil)

        // The lists were let go: the end is the machine's.
        store.move([Listing.tab(2)], before: nil, in: work.id)

        #expect(work.tabs.map(\.id) == [3, 1, 9, 2].map(Listing.tab))

        // A workspace to the end of the top level, under a hold again: before the
        // workspace that comes meanwhile.
        let last = try #require(machine.items?.last)
        let first = try #require(machine.items?.first)
        let later = CatalogWorkspace(id: Listing.id("A0", 8), number: 8, name: "Later")

        store.holdLists(true)

        try await another([.create(id: 1, later)], seenBy: store)

        #expect(machine.items?.last == last)

        store.move([first.id], before: nil, in: .topLevel(of: machine.id))

        let items = try #require(machine.items)

        #expect(items.count >= 3)
        #expect(Array(items.suffix(2).map(\.id)) == [first.id, .workspace(Listing.workspace(8))])
        #expect(items.dropLast(2).last == last)
        #expect(store.failedChanges == nil)
    }

    /// Under a hold another Zutto moves the last tab shown to the front, or splits
    /// it: "to the end" is behind every tab that is shown, and never between two
    /// panes or before the split. The same for the list's items.
    @Test func theEndUnderAHoldIsBehindEverythingThatIsShown() async throws {
        let (store, machine) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))

        store.holdLists(true)

        try await another([.move(id: 1, workspace: Self.workspace(1), session: Self.session(3), to: 0)], seenBy: store)

        #expect(work.tabs.map(\.id) == [1, 2, 3].map(Listing.tab))

        store.move([Listing.tab(1)], before: nil, in: work.id)

        #expect(work.tabs.map(\.id) == [3, 2, 1].map(Listing.tab))
        #expect(await eventually { agent.catalog?.sessions(in: Self.workspace(1)).map(\.id) == [3, 2, 1].map(Self.session) })

        // The last tab is split, and another one comes behind the split.
        let panes = CatalogSplitNode.split(axis: .horizontal, ratio: 0.5, first: .pane(session: Self.session(1)), second: .pane(session: Self.session(9)))

        store.holdLists(true)

        try await another([
            .create(id: 1, session: Self.session(9), in: Self.workspace(1), name: "pane"),
            .split(id: 2, split: Listing.id("90", 9), layout: panes),
            .create(id: 3, session: Self.session(10), in: Self.workspace(1), name: "theirs"),
        ], seenBy: store)

        #expect(work.tabs.map(\.id) == [3, 2, 1].map(Listing.tab))

        store.move([Listing.tab(3)], before: nil, in: work.id)

        #expect(work.tabs.map(\.id) == [2, 1, 9, 3, 10].map(Listing.tab))
        #expect(await eventually { agent.catalog?.sessions(in: Self.workspace(1)).map(\.id) == [2, 1, 9, 3, 10].map(Self.session) })

        // The list's last item is moved to the front.
        let items = try #require(machine.items?.map(\.id))
        let last = try #require(items.last)

        store.holdLists(true)

        // The last item of the played machine is a workspace.
        guard case .workspace(let moved) = last else {
            Issue.record("the last item is no workspace")

            return
        }

        try await another([.move(id: 1, workspace: moved.inCatalog, into: nil, to: 0)], seenBy: store)

        #expect(machine.items?.map(\.id) == items)

        store.move([items[0]], before: nil, in: .topLevel(of: machine.id))

        #expect(machine.items?.map(\.id) == [last] + items[1..<(items.count - 1)] + [items[0]])
        #expect(store.failedChanges == nil)
    }

    /// What stands behind the last thing that was seen, as a value.
    @Test func whatStandsBehindTheLastThingSeen() {
        // Nothing came behind: the end is the end.
        #expect(Showing.firstBehind([1, 2, 3], in: [1, 2, 3], without: [1]) == nil)
        #expect(Showing.firstBehind([1, 2, 3], in: [0, 1, 2, 3], without: [2]) == nil)

        // What came behind the last one seen, and stays.
        #expect(Showing.firstBehind([1, 2, 3], in: [1, 2, 3, 9, 8], without: [1]) == 9)
        #expect(Showing.firstBehind([1, 2, 3], in: [1, 2, 3, 9, 8], without: [1, 9]) == 8)

        // The last one seen went, or is what moves: the one before it counts.
        #expect(Showing.firstBehind([1, 2, 3], in: [1, 2, 9], without: [1]) == 9)
        #expect(Showing.firstBehind([1, 2, 3], in: [1, 2, 3, 9], without: [3]) == 9)

        // The last one seen was moved up: the end is behind all that were seen.
        #expect(Showing.firstBehind([1, 2, 3], in: [3, 1, 2], without: [1]) == nil)
        #expect(Showing.firstBehind([1, 2, 3, 4], in: [4, 1, 2, 3], without: [1]) == nil)
        #expect(Showing.firstBehind([1, 2, 3], in: [3, 1, 2, 9], without: [1]) == 9)
        #expect(Showing.firstBehind([1, 2, 3], in: [3, 9, 1, 2], without: [2]) == nil)

        // Nothing that was seen is there: everything came since.
        #expect(Showing.firstBehind([1, 2], in: [8, 9], without: []) == 8)
        #expect(Showing.firstBehind([Int](), in: [], without: []) == nil)
        #expect(Showing.firstBehind([], in: [8, 9], without: []) == 8)
    }

    /// Leaving the app lets the lists go, and so does becoming active again when it
    /// was not left, as after the system's own screens: a screen that was not told
    /// how its drag ended holds nothing for good. Nothing is held while the app is
    /// away.
    @Test func leavingTheAppAndBecomingActiveLetTheListsGo() async throws {
        let (store, machine) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))

        // Active again, without having been away: nothing reconnects, and the
        // lists show what the machine has.
        store.holdLists(true)

        try await another([.close(id: 1, session: Self.session(3))], seenBy: store)

        #expect(work.tabs.count == 3)

        store.becameActive()

        #expect(!store.state.holdsLists)
        #expect(work.tabs.map(\.id) == [1, 2].map(Listing.tab))
        #expect(machine.standing == .connected)

        // A drag that goes on says so at its next update, and holds again.
        store.holdLists(true)

        #expect(store.state.holdsLists)

        try await another([.close(id: 1, session: Self.session(1))], seenBy: store)

        #expect(work.tabs.count == 2)

        store.enteredBackground()

        #expect(!store.state.holdsLists)
        #expect(work.tabs.map(\.id) == [2].map(Listing.tab))

        store.holdLists(true)

        #expect(!store.state.holdsLists)
        #expect(await eventually { !bench.background.isHeld })

        store.becameActive()

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(!store.state.holdsLists)
        #expect(work.tabs.map(\.id) == [2].map(Listing.tab))
    }

    // MARK: The held list, as a value

    /// What a held list is made of: the list before, with what each thing says now.
    @Test func aHeldListKeepsItsPlacesAndSaysWhatIsSaidNow() throws {
        let old = try #require(ListShown(Listing.catalog, of: Listing.machine, called: Listing.name))
        var known = Listing.catalog

        known.phase = .ready

        _ = known.ask { .rename(id: $0, workspace: Self.workspace(1), session: Self.session(1), to: "renamed") }
        _ = known.ask { .move(id: $0, workspace: Self.workspace(2), session: Self.session(2), to: 0) }
        _ = known.ask { .close(id: $0, workspace: Self.workspace(4)) }
        _ = known.ask { .create(id: $0, session: Self.session(9), in: Self.workspace(1)) }

        let now = try #require(ListShown(known, of: Listing.machine, called: Listing.name))
        let held = now.holding(old)

        // The places are the old list's.
        #expect(held.items == old.items)
        #expect(held.workspaces == old.workspaces)
        #expect(held.order == old.order)
        #expect(Set(held.tabs.keys) == Set(old.tabs.keys))
        #expect(Set(held.shownWorkspaces.keys) == Set(old.shownWorkspaces.keys))
        #expect(held.folders.mapValues(\.items) == old.folders.mapValues(\.items))
        #expect(held.shownWorkspaces.mapValues(\.tabs) == old.shownWorkspaces.mapValues(\.tabs))
        #expect(held.tabs.mapValues(\.workspace) == old.tabs.mapValues(\.workspace))

        // What each thing says is of now, and what went says what it said.
        #expect(held.tabs[Listing.tab(1)]?.label == "renamed")
        #expect(held.tabs[Listing.tab(6)] == old.tabs[Listing.tab(6)])
        #expect(held.shownWorkspaces[Listing.workspace(4)] == old.shownWorkspaces[Listing.workspace(4)])
        #expect(held.counts == now.counts)

        // A list of which nothing came, went or moved is held as it is.
        var renamed = Listing.catalog

        _ = renamed.ask { .rename(id: $0, workspace: Self.workspace(1), session: Self.session(1), to: "renamed") }

        let same = try #require(ListShown(renamed, of: Listing.machine, called: Listing.name))

        #expect(same.holding(old) == same)
        #expect(old.holding(old) == old)
    }

    /// The reducer's part: a screen holds and lets go, the person's own change,
    /// becoming active and leaving let go, and nothing is held while the app is
    /// away.
    @Test func whatHoldsAndWhatLetsGo() {
        var state = MobileState()

        state.presence = .there

        _ = mobileReduce(state: &state, action: .holdLists(true))
        #expect(state.holdsLists)

        _ = mobileReduce(state: &state, action: .change(.putAwayWhatFailed))
        #expect(state.holdsLists)

        _ = mobileReduce(state: &state, action: .change(.renameTab(Listing.tab(1), to: "x")))
        #expect(!state.holdsLists)

        _ = mobileReduce(state: &state, action: .holdLists(true))
        _ = mobileReduce(state: &state, action: .tab(.startAgain(Listing.tab(1))))
        #expect(!state.holdsLists)

        _ = mobileReduce(state: &state, action: .holdLists(true))
        _ = mobileReduce(state: &state, action: .holdLists(false))
        #expect(!state.holdsLists)

        _ = mobileReduce(state: &state, action: .holdLists(true))
        _ = mobileReduce(state: &state, action: .becameActive(at: .now))
        #expect(!state.holdsLists)
        #expect(state.presence == .there)

        _ = mobileReduce(state: &state, action: .holdLists(true))
        _ = mobileReduce(state: &state, action: .enteredBackground)
        #expect(!state.holdsLists)

        _ = mobileReduce(state: &state, action: .holdLists(true))
        #expect(!state.holdsLists)
    }
}
