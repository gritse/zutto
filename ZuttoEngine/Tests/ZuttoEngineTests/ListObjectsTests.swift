//
//  ListObjectsTests.swift
//  ZuttoEngineTests
//

import Foundation
import Observation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// The objects of the list through the store, on a played machine whose agent keeps
/// the catalog of `Listing`: what a screen can count on. One object for one id in the
/// whole run, a list that never holds one that went, a property that tells whoever
/// read it and nobody else, and the sums.
@MainActor
@Suite(.timeLimit(.minutes(2)))
struct ListObjectsTests {
    /// The keychain has the installation's id, so the first id that is made is the
    /// first machine's, which `Listing` names.
    private let bench = Bench(keychain: [.installation: Golden.installation])

    private static let host = "attic.example"

    /// Zutto on the machine, and another Zutto's connection to it, which changes
    /// things there.
    private var agent: FakeAgentChannel {
        bench.agents[Self.host].agent
    }

    /// The agent's catalog and what it tells beside it, as the fixture has them.
    private func fill(_ agent: FakeAgentChannel) {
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
    }

    /// A store with the app in front and the machine connected: the first machine
    /// that is added, as `Listing` names it.
    private func connected() async throws -> (store: ZuttoStore, machine: Machine) {
        fill(agent)

        let store = await bench.store()
        let machine = try await add(to: store)

        return (store, machine)
    }

    private func add(_ name: String = Listing.name, host: String = host, to store: ZuttoStore) async throws -> Machine {
        let held = bench.ssh.held
        let id = try #require(store.addAndSave(.sample(name, host: host)))
        let machine = try #require(store.machine(id))

        #expect(await eventually { bench.ssh.held == held + 1 })

        bench.ssh.answerNewest(.loggedIn)

        #expect(await eventually { machine.standing == .connected && machine.items != nil })

        return machine
    }

    /// Whether whoever reads `read` is told of what `change` does.
    private func isTold(of change: () async -> Void, reading read: () -> Void) async -> Bool {
        let told = Told()

        withObservationTracking(read) {
            told.value = true
        }

        await change()

        return told.value
    }

    private nonisolated final class Told: @unchecked Sendable {
        var value = false
    }

    /// Something happens on the machine, and the store has taken it.
    private func happen(_ event: CatalogEvent, in store: ZuttoStore, until holds: @escaping () -> Bool) async {
        agent.happen(event)

        #expect(await eventually(holds))
    }

    /// The store has taken everything the machine's agent told so far: one more thing
    /// is told that shows, the title of the tab that is called by its title, and what
    /// an agent tells comes in the order it told it.
    private func taken(by store: ZuttoStore) async {
        let title = "taken \(UUID().uuidString.prefix(8))"

        await happen(.status([:], titles: [Listing.id("50", 6): title]), in: store) { store.tab(Listing.tab(6))?.label == title }
    }

    /// Whoever reads the store's sums, and reads them again each time they are told.
    @MainActor
    private final class SumsWatch {
        private let store: ZuttoStore

        /// The tabs with news and the tabs counted, each time either was told.
        private(set) var seen: [[Int]]

        init(_ store: ZuttoStore) {
            self.store = store
            seen = [[store.tabsWithNews.count, store.counts.tabs]]
            watch()
        }

        private func watch() {
            withObservationTracking {
                _ = (store.tabsWithNews, store.counts)
            } onChange: { [weak self] in
                Task { @MainActor in
                    guard let self else {
                        return
                    }

                    self.seen.append([self.store.tabsWithNews.count, self.store.counts.tabs])
                    self.watch()
                }
            }
        }
    }

    /// Another Zutto asks the machine's agent for a change, and the store has taken
    /// what the agent told of it.
    private func ask(_ request: CatalogRequest, until holds: @escaping () -> Bool) async throws {
        let other = agent.joined()

        _ = try await other.connect()
        other.send(.subscribe(id: 1, since: 0))
        other.send(request)

        #expect(await eventually(holds))

        other.disconnect()
    }

    // MARK: The list

    /// Until the machine's agent told its catalog there is nothing yet, which is not
    /// an empty list; then the list is there, as objects: folders in folders,
    /// workspaces, tabs, with what each says.
    @Test func theListAppearsWhenTheAgentToldIt() async throws {
        fill(agent)

        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample(Listing.name, host: Self.host)))
        let machine = try #require(store.machine(id))

        #expect(machine.items == nil)
        #expect(machine.workspaces == nil)
        #expect(machine.counts == TabCounts(tabs: 0))
        #expect(store.tab(Listing.tab(1)) == nil)

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })

        let items = try #require(machine.items)

        #expect(items.map(\.id) == [.workspace(Listing.workspace(4)), .folder(Listing.folder(1)), .folder(Listing.folder(3)), .workspace(Listing.workspace(3))])

        guard case .workspace(let deploy) = items[0], case .folder(let infra) = items[1], case .folder(let empty) = items[2] else {
            Issue.record("the items are not a workspace and two folders")

            return
        }

        #expect(deploy.label == "deploy")
        #expect(deploy.icon == "swift")
        #expect(deploy.tabs.map(\.label) == ["deploy", "logs", "old"])
        #expect(deploy.tabs.map(\.signal) == [.failed, nil, nil])
        #expect(deploy.tabs.map(\.workspace) == [deploy.id, deploy.id, deploy.id])
        #expect(deploy.signal == .failed)

        #expect(infra.name == "Infra")
        #expect(infra.items.map(\.id) == [.workspace(Listing.workspace(1)), .folder(Listing.folder(2))])
        #expect(infra.signal == .needsYou)
        #expect(infra.counts == TabCounts(tabs: 5, [.working: 1, .finished: 1, .needsYou: 1]))
        #expect(empty.items.isEmpty)

        guard case .workspace(let work) = infra.items[0], case .folder(let dns) = infra.items[1], case .workspace(let attic) = dns.items[0] else {
            Issue.record("the folder has no workspace and folder in it")

            return
        }

        #expect(work.label == "Work" && work.name == "Work" && work.color == .blue && work.runsClaudeCode)
        #expect(attic.label == "Attic")
        #expect(attic.tabs.map(\.phase) == [.ended(.lost), .running])
        #expect(attic.tabs[1].signalSince == Date(timeIntervalSince1970: 1_798_113_700))
        #expect(work.tabs.map(\.running) == [.program("claude"), .program("vim"), .prompt])
        #expect(work.tabs.map(\.directory) == ["/home/me/work", "/home/me/notes", "/srv/app"])

        // Every workspace, folders opened out; and the lookups hand out the same objects.
        #expect(machine.workspaces == [deploy, work, attic, try #require(store.workspace(Listing.workspace(3)))])
        #expect(store.workspace(Listing.workspace(1)) === work)
        #expect(store.tab(Listing.tab(1)) === work.tabs[0])
        #expect(machine.counts == TabCounts(tabs: 8, [.working: 1, .finished: 1, .needsYou: 1, .failed: 1]))

        // The sums of the machines that are connected: the most urgent first.
        #expect(store.counts == machine.counts)
        #expect(store.tabsWithNews.map(\.id) == [5, 6, 2].map(Listing.tab))
    }

    // MARK: Identity

    /// For one id the store hands out one object in the whole run: through whatever
    /// happens to it, through the app's leaving and return, and when a tab that
    /// was closed comes back while anybody still holds it. A tab that is moved keeps
    /// its id and its object.
    @Test func oneIdHasOneObjectInTheWholeRun() async throws {
        let (store, machine) = try await connected()
        let tab = try #require(store.tab(Listing.tab(2)))
        let work = try #require(store.workspace(Listing.workspace(1)))
        let attic = try #require(store.workspace(Listing.workspace(2)))
        let items = try #require(machine.items)

        // Something happens to it.
        await happen(.status([Listing.id("50", 2): [CatalogProgramStatus(id: "", state: "working")]]), in: store) { tab.signal == .working }

        #expect(store.tab(Listing.tab(2)) === tab)
        #expect(work.tabs[1] === tab)

        // Moved to another workspace, it is the same tab under the same id.
        try await ask(.move(id: 2, workspace: Listing.id("A0", 2), session: Listing.id("50", 2), to: 0)) { tab.workspace == attic.id }

        #expect(attic.tabs.first === tab)
        #expect(work.tabs.map(\.id) == [1, 3].map(Listing.tab))
        #expect(store.tab(Listing.tab(2)) === tab)

        // The app is left and returned to.
        store.enteredBackground()

        #expect(machine.items == items)

        store.becameActive()

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(machine.items == items)
        #expect(store.tab(Listing.tab(2)) === tab)
        #expect(store.workspace(Listing.workspace(1)) === work)

        // Closed, and back under its id, as when its machine refused the closing.
        let session = try #require(agent.catalog?.session(Listing.id("50", 2)))

        try await ask(.close(id: 2, session: session.id)) { store.tab(Listing.tab(2)) == nil }
        try await ask(.create(id: 2, session: session.id, in: Listing.id("A0", 1))) { store.tab(Listing.tab(2)) != nil }

        #expect(store.tab(Listing.tab(2)) === tab)
        #expect(tab.workspace == work.id)
        #expect(work.tabs.last === tab)
    }

    /// A tab that went is out of every list and of the lookup in the same moment,
    /// keeps what it said last, and changes no more; nobody holds it but whoever
    /// kept it, so it is freed when they let go.
    @Test func aThingThatWentIsOutOfEveryListAtOnceAndKeepsWhatItSaid() async throws {
        let (store, machine) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))

        weak var gone: WorkspaceTab?

        do {
            let tab = try #require(store.tab(Listing.tab(1)))

            gone = tab

            // The moment the workspace's list says so, the lookup and the sums do too: they are read in the
            // same turn in which the list is first seen without the tab.
            var seen: [String] = []
            var atThatMoment: [Bool] = []

            withObservationTracking {
                _ = work.tabs
            } onChange: {
                MainActor.assumeIsolated {
                    seen.append("told")
                }
            }

            try await ask(.close(id: 2, session: Listing.id("50", 1))) {
                guard !work.tabs.contains(tab) else {
                    return false
                }

                atThatMoment = [store.tab(tab.id) == nil, machine.counts.tabs == 7, store.counts.tabs == 7, work.counts.tabs == 2]

                return true
            }

            #expect(seen == ["told"])
            #expect(atThatMoment == [true, true, true, true])
            #expect(store.tab(tab.id) == nil)
            #expect(work.tabs.map(\.id) == [2, 3].map(Listing.tab))
            #expect(machine.counts.tabs == 7)
            #expect(work.runsClaudeCode == false)
            #expect(work.signal == .finished)

            // Its object says what it said last.
            #expect(tab.label == "build")
            #expect(tab.signal == .working)
            #expect(tab.workspace == work.id)
        }

        #expect(gone == nil)

        // A whole workspace, and a folder with what is in it.
        let dns = try #require(machine.items?.compactMap { item -> WorkspaceFolder? in
            if case .folder(let folder) = item, case .folder(let inside) = folder.items.last {
                return inside
            }

            return nil
        }.first)

        let attic = try #require(store.workspace(Listing.workspace(2)))
        let tabs = attic.tabs

        try await ask(.close(id: 2, workspace: Listing.id("A0", 2))) { store.workspace(Listing.workspace(2)) == nil }

        #expect(dns.items.isEmpty)
        #expect(tabs.allSatisfy { store.tab($0.id) == nil })
        #expect(machine.workspaces?.map(\.id) == [4, 1, 3].map(Listing.workspace))
        #expect(machine.counts.tabs == 5)

        // What went changes no more, whatever happens where it was.
        let said = (attic.label, attic.tabs, tabs.map(\.label), tabs.map(\.signal))

        await happen(.status([Listing.id("50", 5): [CatalogProgramStatus(id: "", state: "done")]], titles: [Listing.id("50", 5): "a title"]), in: store) {
            agent.titles[Listing.id("50", 5)] == "a title"
        }

        await taken(by: store)

        #expect((attic.label, attic.tabs, tabs.map(\.label), tabs.map(\.signal)) == said)
    }

    // MARK: Observation

    /// What a screen reads beside one tab's dot, which a change of that dot leaves
    /// alone.
    private func others(than tab: WorkspaceTab, in store: ZuttoStore, of machine: Machine) throws -> [(String, () -> Void)] {
        let work = try #require(store.workspace(Listing.workspace(1)))
        let deploy = try #require(store.workspace(Listing.workspace(4)))
        let other = try #require(store.tab(Listing.tab(2)))

        return [
            ("the tab's label and name", { _ = (tab.label, tab.name) }),
            ("the tab's directory, phase and what runs in it", { _ = (tab.directory, tab.phase, tab.running, tab.workspace) }),
            ("another tab's signal", { _ = (other.signal, other.label) }),
            ("the workspace's tabs", { _ = work.tabs }),
            ("the workspace's label, icon and colour", { _ = (work.label, work.name, work.icon, work.color) }),
            ("another workspace's signal and counts", { _ = (deploy.signal, deploy.counts, deploy.tabs) }),
            ("the machine's items and workspaces", { _ = (machine.items, machine.workspaces) }),
            ("the machine's standing", { _ = (machine.standing, machine.name, machine.agentVersion, machine.sameAs) }),
            ("the list of machines", { _ = store.machines }),
            ("the lookup of a tab and of a workspace", { _ = (store.tab(tab.id), store.workspace(work.id)) }),
        ]
    }

    /// A changed signal tells the one tab's dot, and whoever read the sums above it:
    /// its workspace's, its folder's, its machine's and the store's. Nobody else.
    @Test func aChangedSignalTellsOneRowAndWhoeverReadTheSums() async throws {
        let (store, machine) = try await connected()
        let tab = try #require(store.tab(Listing.tab(3)))
        let work = try #require(store.workspace(Listing.workspace(1)))
        let session = Listing.id("50", 3)

        guard case .folder(let infra)? = machine.items?[1] else {
            Issue.record("the machine's second item is no folder")

            return
        }

        let states = ["blocked", "working", "error", "done", "idle"]
        var changes = 0

        // The next state, which is another one than the tab's each time.
        func change() async {
            let state = states[changes % states.count]

            changes += 1
            let signal: ZuttoEngine.TabSignal = ["blocked": .needsYou, "working": .working, "error": .failed, "done": .finished, "idle": .idle][state] ?? .idle

            await happen(.status([session: [CatalogProgramStatus(id: "", state: state)]]), in: store) { tab.signal == signal }
        }

        #expect(tab.signal == nil)
        #expect(await isTold(of: change, reading: { _ = tab.signal }))
        #expect(tab.signal == .needsYou)

        // The sums: needs you is the most urgent there is, and news.
        #expect(await isTold(of: change, reading: { _ = work.counts }))
        #expect(await isTold(of: change, reading: { _ = infra.counts }))
        #expect(await isTold(of: change, reading: { _ = machine.counts }))
        #expect(await isTold(of: change, reading: { _ = store.counts }))
        #expect(await isTold(of: change, reading: { _ = store.tabsWithNews }))
        #expect(tab.signal == .needsYou)
        #expect(work.signal == .needsYou && infra.signal == .needsYou)
        #expect(store.tabsWithNews.map(\.id) == [3, 5, 6, 2].map(Listing.tab))

        // A workspace's signal is told when the most urgent of its tabs is another: working, as its first tab is.
        #expect(await isTold(of: change, reading: { _ = work.signal }))
        #expect(work.signal == .working)

        // And nobody else, whatever the change.
        for (what, read) in try others(than: tab, in: store, of: machine) {
            let before = tab.signal

            #expect(await !isTold(of: change, reading: read), "\(what)")
            #expect(tab.signal != before, "\(what)")
        }
    }

    /// Thirty tabs, each with a reader of its dot, and one program reports: one
    /// reader is told.
    @Test func ofThirtyReadersOfADotOneIsTold() async throws {
        var catalog = Catalog(id: "C0000000-0000-4000-8000-000000000030", workspaces: [CatalogWorkspace(id: Listing.id("A0", 1), number: 1)])

        catalog.sessions = (1...30).map { CatalogSession(id: Listing.id("50", $0), socket: "", workspace: Listing.id("A0", 1)) }
        agent.catalog = catalog

        let store = await bench.store()
        let machine = try await add(to: store)
        let tabs = try #require(machine.workspaces?.first?.tabs)
        var told = 0

        #expect(tabs.count == 30)

        for tab in tabs {
            withObservationTracking {
                _ = tab.signal
            } onChange: {
                MainActor.assumeIsolated {
                    told += 1
                }
            }
        }

        await happen(.status([Listing.id("50", 17): [CatalogProgramStatus(id: "", state: "blocked")]]), in: store) { tabs[16].signal == .needsYou }

        #expect(told == 1)
        #expect(tabs.count { $0.signal != nil } == 1)
        #expect(store.counts == TabCounts(tabs: 30, [.needsYou: 1]))
    }

    /// A changed title tells the tab's label, and its workspace's when that is
    /// called after it; not a dot, and no list.
    @Test func aChangedTitleTellsTheLabelsThatSayIt() async throws {
        let (store, machine) = try await connected()
        let tab = try #require(store.tab(Listing.tab(6)))
        let deploy = try #require(store.workspace(Listing.workspace(4)))
        var count = 0

        func change() async {
            count += 1

            let title = "deploy \(count)"

            await happen(.status([:], titles: [Listing.id("50", 6): title]), in: store) { tab.label == title }
        }

        #expect(await isTold(of: change, reading: { _ = tab.label }))
        #expect(await isTold(of: change, reading: { _ = deploy.label }))
        #expect(deploy.label == "deploy 2")

        for (what, read) in [
            ("the tab's dot", { _ = (tab.signal, tab.signalSince, tab.runsClaudeCode) }),
            ("its workspace's tabs and sums", { _ = (deploy.tabs, deploy.signal, deploy.counts) }),
            ("another tab's label", { _ = deploy.tabs[1].label }),
            ("the machine's items and counts", { _ = (machine.items, machine.workspaces, machine.counts) }),
            ("the store's sums and lookups", { _ = (store.counts, store.tabsWithNews, store.tab(tab.id)) }),
        ] as [(String, () -> Void)] {
            #expect(await !isTold(of: change, reading: read), "\(what)")
        }

        // A named tab is not called by its title, and a named workspace not after its tab.
        let build = try #require(store.tab(Listing.tab(1)))
        let work = try #require(store.workspace(Listing.workspace(1)))
        let title = { await happen(.status([:], titles: [Listing.id("50", 1): "another title"]), in: store) { agent.titles[Listing.id("50", 1)] == "another title" } }

        #expect(await !isTold(of: {
            await title()
            await taken(by: store)
        }, reading: { _ = (build.label, work.label) }))
    }

    /// A changed order tells the list that changed, and nothing of what is in it:
    /// no label, no dot, and no lookup, as nothing came or went.
    @Test func aChangedOrderTellsTheListAndNothingInIt() async throws {
        let (store, machine) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))
        let tabs = work.tabs
        var index = 0

        // The first tab goes to the end, each time.
        func move() async {
            index += 1

            let first = work.tabs[0]

            try? await ask(.move(id: 100 + index, workspace: Listing.id("A0", 1), session: first.id.id.inCatalog, to: 2)) { work.tabs.last === first }
        }

        #expect(await isTold(of: move, reading: { _ = work.tabs }))
        #expect(work.tabs == [tabs[1], tabs[2], tabs[0]])

        // An unnamed workspace is called after its first tab: its label follows the order. This one has a name.
        for (what, read) in [
            ("a tab's label and dot", { _ = (tabs[0].label, tabs[0].signal, tabs[1].label, tabs[2].workspace) }),
            ("the workspace's label and sums", { _ = (work.label, work.signal, work.counts, work.runsClaudeCode) }),
            ("the machine's items, workspaces and counts", { _ = (machine.items, machine.workspaces, machine.counts) }),
            ("the lookups", { _ = (store.tab(tabs[0].id), store.workspace(work.id)) }),
            ("the store's counts", { _ = store.counts }),
        ] as [(String, () -> Void)] {
            #expect(await !isTold(of: move, reading: read), "\(what)")
        }

        // Workspaces and folders among themselves: the machine's items, and every workspace in the list's order.
        let moved = { try? await ask(.move(id: 200, workspace: Listing.id("A0", 3), to: 0)) { machine.items?.first?.id == .workspace(Listing.workspace(3)) } }

        #expect(await isTold(of: { await moved() }, reading: { _ = machine.items }))
        #expect(machine.workspaces?.map(\.id) == [3, 4, 1, 2].map(Listing.workspace))
    }

    /// A tab that goes and comes back tells its workspace's list each time, whoever
    /// looked an id up, and the sums.
    @Test func aTabThatGoesAndComesBackTellsTheListTheLookupsAndTheSums() async throws {
        let (store, machine) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))
        let tab = try #require(store.tab(Listing.tab(2)))
        var isThere = true

        func change() async {
            isThere.toggle()

            if isThere {
                try? await ask(.create(id: 2, session: Listing.id("50", 2), in: Listing.id("A0", 1))) { store.tab(tab.id) != nil }
            } else {
                try? await ask(.close(id: 2, session: Listing.id("50", 2))) { store.tab(tab.id) == nil }
            }
        }

        for (what, read) in [
            ("the workspace's tabs", { _ = work.tabs }),
            ("the lookup of the tab", { _ = store.tab(tab.id) }),
            ("the lookup of any other tab", { _ = store.tab(Listing.tab(7)) }),
            ("the workspace's counts", { _ = work.counts }),
            ("the machine's counts", { _ = machine.counts }),
            ("the store's counts", { _ = store.counts }),
        ] as [(String, () -> Void)] {
            #expect(await isTold(of: change, reading: read), "\(what)")
        }

        #expect(store.tab(tab.id) === tab)

        // It came back without what its program had reported: it is no news any more.
        #expect(store.tabsWithNews.contains(tab) == false)

        let first = work.tabs[0]
        let deploy = try #require(store.workspace(Listing.workspace(4)))

        for (what, read) in [
            ("the machine's items and workspaces", { _ = (machine.items, machine.workspaces) }),
            ("another workspace's tabs and sums", { _ = (deploy.tabs, deploy.counts, deploy.signal) }),
            ("another tab", { _ = (first.label, first.signal, first.workspace) }),
            ("the list of machines", { _ = store.machines }),
        ] as [(String, () -> Void)] {
            #expect(await !isTold(of: change, reading: read), "\(what)")
        }
    }

    // MARK: The sums

    /// The store's sums are of the machines whose list is known and that are
    /// connected or being connected to: one that is in trouble keeps its list, and
    /// its tabs are no news and are not counted until it is connected again.
    @Test func theStoresSumsAreOfTheMachinesThatAreConnectedOrBeingConnectedTo() async throws {
        let (store, machine) = try await connected()
        let items = try #require(machine.items)

        #expect(store.counts.tabs == 8)
        #expect(store.tabsWithNews.count == 3)

        let link = try #require(bench.ssh.links.last)

        link.tell(.ended(.machineClosed))

        #expect(await eventually { machine.standing == .troubled(Trouble(.connectionLost, isTriedAgain: true)) })
        #expect(machine.items == items)
        #expect(machine.counts.tabs == 8)
        #expect(store.counts == TabCounts(tabs: 0))
        #expect(store.tabsWithNews.isEmpty)
        #expect(store.tab(Listing.tab(1)) != nil)
        #expect(await eventually { bench.timing.waits.last == .milliseconds(500) })

        bench.timing.elapse(.milliseconds(500))

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(store.counts.tabs == 8)
        #expect(store.tabsWithNews.map(\.id) == [5, 6, 2].map(Listing.tab))
    }

    /// The sums stay as they are while the app is left and when it comes back: the
    /// machine is only being connected to again, and its list is kept. Whoever reads
    /// them is told nothing, and never sees them empty in between.
    @Test func theSumsStayWhileTheAppIsLeftAndComesBack() async throws {
        let (store, machine) = try await connected()
        let news = store.tabsWithNews
        let watch = SumsWatch(store)

        #expect(watch.seen == [[3, 8]])

        for _ in 1...2 {
            store.enteredBackground()

            #expect(store.tabsWithNews == news)
            #expect(store.counts.tabs == 8)
            #expect(await eventually { !bench.background.isHeld })
            #expect(store.tabsWithNews == news)

            store.becameActive()

            #expect(machine.standing != .connected)
            #expect(store.tabsWithNews == news)
            #expect(store.counts.tabs == 8)
            #expect(await eventually { bench.ssh.held == 1 })

            bench.ssh.answer(.loggedIn)

            #expect(await eventually { machine.standing == .connected })
            await taken(by: store)

            #expect(store.tabsWithNews == news)
        }

        #expect(watch.seen == [[3, 8]])

        // A machine that does not take the login at the return is in trouble, and drops out.
        store.enteredBackground()

        #expect(await eventually { !bench.background.isHeld })

        store.becameActive()

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.trouble(.loginRefused))

        #expect(await eventually {
            if case .troubled(let trouble) = machine.standing {
                trouble.kind == .loginRefused
            } else {
                false
            }
        })
        #expect(await eventually { watch.seen == [[3, 8], [0, 0]] })
        #expect(machine.counts.tabs == 8)
    }

    /// A machine whose list was never told in this run is in no sum, connected to
    /// or not; and two machines whose agents say no id for their catalogs are two.
    @Test func aMachineWithoutAListIsInNoSumAndCatalogsWithoutAnIdAreNotTheSame() async throws {
        let store = await bench.store()
        let one = try #require(store.addAndSave(.sample("One", host: "one.example")))
        let two = try #require(store.addAndSave(.sample("Two", host: "two.example")))

        #expect(store.counts == TabCounts(tabs: 0))

        for (id, session) in [(one, 1), (two, 2)] {
            let catalog = Catalog(
                id: "",
                revision: 1,
                workspaces: [CatalogWorkspace(id: Listing.id("A0", session), number: 1)],
                sessions: [CatalogSession(id: Listing.id("50", session), socket: "", workspace: Listing.id("A0", session))]
            )

            store.send(.catalog(.told(id.catalog, .snapshot(catalog, statuses: [Listing.id("50", session): [CatalogProgramStatus(id: "", state: "blocked")]]))))
        }

        #expect(store.machine(one)?.sameAs == nil)
        #expect(store.machine(two)?.sameAs == nil)
        #expect(store.counts == TabCounts(tabs: 2, [.needsYou: 2]))
        #expect(store.tabsWithNews.count == 2)
    }

    /// The tabs with news, across machines: the most urgent first, equal ones in the
    /// list's order, the machines in the order they were added.
    @Test func theTabsWithNewsAreTheMostUrgentFirstAndEqualOnesInTheListsOrder() async throws {
        let (store, _) = try await connected()
        let other = bench.agents["cellar.example"].agent
        var catalog = Catalog(id: "C0000000-0000-4000-8000-0000000000CE", workspaces: [CatalogWorkspace(id: Listing.id("A0", 9), number: 1)])

        catalog.sessions = (1...3).map { CatalogSession(id: Listing.id("50", $0), socket: "", workspace: Listing.id("A0", 9)) }
        other.catalog = catalog
        other.statuses = [
            Listing.id("50", 1): [CatalogProgramStatus(id: "", state: "done")],
            Listing.id("50", 2): [CatalogProgramStatus(id: "", state: "blocked")],
            Listing.id("50", 3): [CatalogProgramStatus(id: "", state: "working")],
        ]

        let cellar = try await add("Cellar", host: "cellar.example", to: store)
        let there: (Int) -> WorkspaceTab.ID = { WorkspaceTab.ID(machine: cellar.id, session: Listing.id("50", $0)) }

        // The same ids on another machine are other tabs.
        #expect(store.tab(there(1)) !== store.tab(Listing.tab(1)))
        #expect(store.counts == TabCounts(tabs: 11, [.working: 2, .finished: 2, .needsYou: 2, .failed: 1]))
        #expect(store.tabsWithNews.map(\.id) == [Listing.tab(5), there(2), Listing.tab(6), Listing.tab(2), there(1)])
    }

    // MARK: One machine under two names

    /// A machine that is listed twice, as under two addresses, is found by the
    /// catalog its Zutto keeps, which is one: the one listed later says which it is
    /// the same as. Each shows the list, with objects and ids of its own; the store
    /// counts its tabs once. When the first goes, the other is the machine.
    @Test func oneMachineUnderTwoNamesIsCountedOnce() async throws {
        let (store, first) = try await connected()

        // The same agent answers at another address.
        fill(bench.agents["attic.lan"].agent)

        let second = try await add("Attic at home", host: "attic.lan", to: store)

        #expect(first.sameAs == nil)
        #expect(second.sameAs == first.id)
        #expect(second.items?.map(\.id).count == 4)
        #expect(second.counts == first.counts)

        // Its own objects, under ids that name it.
        let there = WorkspaceTab.ID(machine: second.id, session: Listing.id("50", 5))

        #expect(store.tab(there) != nil)
        #expect(store.tab(there) !== store.tab(Listing.tab(5)))
        #expect(store.tab(there)?.label == "/var/log")

        #expect(store.counts.tabs == 8)
        #expect(store.tabsWithNews.map(\.id) == [5, 6, 2].map(Listing.tab))

        // Told when it changes, and nothing of the other machine's is.
        #expect(await isTold(of: { store.remove(first.id) }, reading: { _ = second.sameAs }))
        #expect(second.sameAs == nil)
        #expect(store.counts.tabs == 8)
        #expect(store.tabsWithNews.map(\.id) == [5, 6, 2].map { WorkspaceTab.ID(machine: second.id, session: Listing.id("50", $0)) })

        // Another machine altogether is nobody's same.
        bench.agents["cellar.example"].agent.catalog = Catalog(id: "C0000000-0000-4000-8000-0000000000CE")

        let cellar = try await add("Cellar", host: "cellar.example", to: store)

        #expect(cellar.sameAs == nil)
    }

    /// The name a machine was added under first is not reached any more, as an
    /// address at home is once the person left: the machine is connected under its
    /// other name, and its tabs are counted and are news there, once. The second
    /// goes on saying which it is the same as. When the first is connected again,
    /// the sums are its again.
    @Test func aMachineUnderTwoNamesIsCountedUnderTheFirstThatIsReached() async throws {
        let (store, first) = try await connected()

        fill(bench.agents["attic.lan"].agent)

        let second = try await add("Attic on the way", host: "attic.lan", to: store)
        let here: (Int) -> WorkspaceTab.ID = { Listing.tab($0) }
        let there: (Int) -> WorkspaceTab.ID = { WorkspaceTab.ID(machine: second.id, session: Listing.id("50", $0)) }

        #expect(store.tabsWithNews.map(\.id) == [5, 6, 2].map(here))

        let link = try #require(bench.ssh.links.first)

        link.tell(.ended(.machineClosed))

        #expect(await eventually { first.standing == .troubled(Trouble(.connectionLost, isTriedAgain: true)) })
        #expect(second.standing == .connected)
        #expect(second.sameAs == first.id)
        #expect(store.counts == second.counts)
        #expect(store.counts.tabs == 8)
        #expect(store.tabsWithNews.map(\.id) == [5, 6, 2].map(there))
        #expect(await eventually { bench.timing.waits.last == .milliseconds(500) })

        bench.timing.elapse(.milliseconds(500))

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { first.standing == .connected })
        #expect(store.counts.tabs == 8)
        #expect(store.tabsWithNews.map(\.id) == [5, 6, 2].map(here))
    }

    // MARK: Where a shell is

    /// An agent that cannot say where a shell is leaves the folder out of what it
    /// tells of what runs there: the tab goes on showing the last folder it said, as
    /// on the Mac, until it says another or the tab goes.
    @Test func theLastFolderAnAgentSaidIsKept() async throws {
        let (store, _) = try await connected()
        let tab = try #require(store.tab(Listing.tab(1)))
        let session = Listing.id("50", 1)

        #expect(tab.directory == "/home/me/work")

        await happen(.facts([session: CatalogFacts(directory: "/srv/next", atPrompt: true)]), in: store) { tab.directory == "/srv/next" }
        await happen(.facts([session: CatalogFacts(atPrompt: false)]), in: store) { tab.running == .unknown }

        #expect(tab.directory == "/srv/next")

        await happen(.facts([session: CatalogFacts()]), in: store) { store.state.catalog?.machines[Listing.machine.catalog]?.facts[session] == nil }
        await taken(by: store)

        #expect(tab.directory == "/srv/next")
        #expect(store.state.directories[Listing.machine]?[session] == "/srv/next")

        // It goes with the tab, and with what was known of the machine.
        try await ask(.close(id: 2, session: session)) { store.tab(Listing.tab(1)) == nil }

        #expect(store.state.directories[Listing.machine]?[session] == nil)

        store.remove(Listing.machine)

        #expect(store.state.directories[Listing.machine] == nil)
    }

    // MARK: A machine that goes or is another

    /// A machine that is removed takes its tabs out of the lookups; and one that is
    /// reached elsewhere has nothing yet again, as it may be another machine.
    @Test func aMachineThatGoesOrIsAnotherTakesItsListAlong() async throws {
        let (store, machine) = try await connected()
        let tab = try #require(store.tab(Listing.tab(1)))

        let change = { _ = store.change(machine.id, to: .sample(Listing.name, host: "elsewhere.example")) }

        #expect(await isTold(of: change, reading: { _ = store.tab(tab.id) }))
        #expect(machine.host == "elsewhere.example")

        #expect(machine.items == nil)
        #expect(machine.workspaces == nil)
        #expect(machine.counts == TabCounts(tabs: 0))
        #expect(store.tab(tab.id) == nil)
        #expect(store.counts == TabCounts(tabs: 0))
        #expect(tab.label == "build")

        fill(bench.agents["elsewhere.example"].agent)

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.items != nil })
        #expect(store.tab(tab.id) === tab)

        store.remove(machine.id)

        #expect(store.tab(tab.id) == nil)
        #expect(store.workspace(Listing.workspace(1)) == nil)
        #expect(store.tabsWithNews.isEmpty)
    }
}

/// The table that gives a thing that comes back the object it had.
@MainActor
struct WeakTableTests {
    private final class Thing {
        let number: Int

        init(_ number: Int) {
            self.number = number
        }
    }

    @Test func anIdHasTheObjectItHadWhileAnybodyHoldsIt() {
        var table = WeakTable<String, Thing>()
        var held: Thing? = table.object(of: "one") { Thing(1) }

        #expect(table["one"] === held)
        #expect(table.object(of: "one") { Thing(2) } === held)

        held = nil

        #expect(table["one"] == nil)
        #expect(table.object(of: "one") { Thing(3) }.number == 3)
    }

    /// It stays as large as what lives: what is gone is swept out as the table grows.
    @Test func whatIsGoneIsSweptOutAsTheTableGrows() {
        var table = WeakTable<Int, Thing>()
        let kept = (0..<10).map { number in table.object(of: number) { Thing(number) } }

        for number in 10..<10_000 {
            _ = table.object(of: number) { Thing(number) }
        }

        #expect(table.count < 200)
        #expect(kept.allSatisfy { table[$0.number] === $0 })
    }
}
