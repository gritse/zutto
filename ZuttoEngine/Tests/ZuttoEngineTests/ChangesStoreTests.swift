//
//  ChangesStoreTests.swift
//  ZuttoEngineTests
//

import Foundation
import Observation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// The changes through the store, as a screen asks them, on a played machine whose
/// agent keeps the catalog of `Listing`: each is in the list before its function
/// returns, reaches the machine, and says so when it fails. The cases of what the
/// phone does on top of the shared requests are each one test here.
@MainActor
@Suite(.timeLimit(.minutes(2)))
struct ChangesStoreTests {
    /// The keychain has the installation's id, so the first id that is made is the
    /// first machine's, which `Listing` names, and the next ones are what is new.
    private let bench = Bench(keychain: [.installation: Golden.installation])

    private static let host = "attic.example"
    private static let one = Listing.machine

    private var played: PlayedAgent {
        bench.agents[Self.host]
    }

    /// Zutto on the machine.
    private var agent: FakeAgentChannel {
        played.agent
    }

    private static func session(_ number: Int) -> String {
        Listing.id("50", number)
    }

    private static func workspace(_ number: Int) -> String {
        Listing.id("A0", number)
    }

    /// One failed change of the machine's as the notice has it: the first of its
    /// run, unless told otherwise.
    private static func failed(_ what: FailedChange.What, _ label: String?, _ why: FailedChange.Why, id: Int = 1) -> FailedChanges {
        FailedChanges([FailedChange(id: id, machine: one, what: what, label: label, why: why)])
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

    /// A store with the app in front and the machine connected.
    private func connected() async throws -> (store: ZuttoStore, machine: Machine) {
        fill(agent)

        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample(Listing.name, host: Self.host)))
        let machine = try #require(store.machine(id))

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected && machine.items != nil })
        #expect(id == Self.one)

        return (store, machine)
    }

    /// The app is left.
    private func leave(_ store: ZuttoStore) async {
        store.enteredBackground()

        #expect(await eventually { !bench.background.isHeld })
    }

    /// The app is back, and the machine connected again: its list is known.
    private func comeBack(to store: ZuttoStore, _ machine: Machine) async {
        store.becameActive()

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
    }

    /// Another Zutto asks the machine's agent for a change, which the agent makes
    /// and tells everyone.
    private func another(_ requests: CatalogRequest...) async throws {
        let other = agent.joined()

        _ = try await other.connect()

        for request in requests {
            other.send(request)
        }

        other.disconnect()
    }

    /// Something changes in the agent's catalog that it tells nobody, as while this
    /// app did not hear: what the app asks next meets a catalog it does not know.
    private func unheard(_ requests: [CatalogRequest]) {
        guard var catalog = agent.catalog else {
            return
        }

        for request in requests {
            _ = catalog.apply(request, socketFolder: "/tmp/zutto")
        }

        agent.catalog = catalog
    }

    /// The requests that changed something, as the phone sent them.
    private var changes: [CatalogRequest] {
        played.asked.filter { $0.ask != CatalogRequest.subscribeWord && $0.ask != CatalogRequest.pingWord }
    }

    // MARK: Shown before the function returns

    @Test func aNewTabIsInTheListBeforeTheFunctionReturns() async throws {
        let (store, machine) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))

        #expect(machine.takesChanges)
        #expect(work.takesChanges)
        #expect(work.tabs.allSatisfy { $0.takesChanges })

        let id = try #require(store.newTab(in: work.id, startingIn: "/srv/app"))
        let tab = try #require(store.tab(id))

        #expect(id.machine == machine.id)
        #expect(tab.phase == .starting)
        #expect(tab.workspace == work.id)
        #expect(tab.takesChanges)
        #expect(work.tabs.last === tab)
        #expect(work.tabs.count == 4)
        #expect(machine.counts.tabs == 9)
        #expect(store.terminal(for: id).cover != .gone)

        // The machine made it, where it was asked to.
        #expect(await eventually { tab.phase == .running })

        let made = try #require(agent.catalog?.session(id.session))

        #expect(made.workspace == Self.workspace(1))
        #expect(made.directory == "/srv/app")
        #expect(agent.catalog?.sessions(in: Self.workspace(1)).last?.id == id.session)
        #expect(store.tab(id) === tab)
        #expect(store.failedChanges == nil)
        #expect(changes.count == 1)
    }

    @Test func aNewWorkspaceReturnsItsTabAndIsTheLastOfItsFolder() async throws {
        let (store, machine) = try await connected()
        let infra = try #require(machine.items?.compactMap { item -> WorkspaceFolder? in
            if case .folder(let folder) = item, folder.id == Listing.folder(1) {
                return folder
            }

            return nil
        }.first)

        let id = try #require(store.newWorkspace(on: machine.id, in: infra.id))
        let tab = try #require(store.tab(id))
        let workspace = try #require(store.workspace(tab.workspace))

        #expect(infra.items.last == .workspace(workspace))
        #expect(workspace.tabs == [tab])
        #expect(machine.workspaces?.contains(workspace) == true)
        #expect(tab.phase == .starting)

        #expect(await eventually { tab.phase == .running })

        let made = try #require(agent.catalog?.workspace(workspace.id.inCatalog))

        // The lowest number no workspace of the machine has: it has 1 to 4.
        #expect(made.number == 5)
        #expect(made.folder == Listing.folder(1).inCatalog)
        #expect(agent.catalog?.sessions(in: made.id).map(\.id) == [id.session])
        #expect(store.failedChanges == nil)

        // At the top level, with the next number.
        let second = try #require(store.newWorkspace(on: machine.id))
        let top = try #require(store.tab(second)?.workspace)

        #expect(machine.items?.last?.id == .workspace(top))
        #expect(await eventually { agent.catalog?.workspace(top.inCatalog)?.number == 6 })
    }

    /// Every change reaches the machine as it was asked, and none tells the
    /// machine a setting.
    @Test func eachChangeReachesTheMachine() async throws {
        let (store, machine) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))
        let deploy = try #require(store.workspace(Listing.workspace(4)))
        let build = try #require(store.tab(Listing.tab(1)))

        // A name, and the automatic one again.
        store.rename(build.id, to: "  compile ")

        #expect(build.name == "compile")
        #expect(build.label == "compile")
        #expect(await eventually { agent.catalog?.session(Self.session(1))?.name == "compile" })

        store.rename(build.id, to: "")

        #expect(build.name == nil)
        #expect(build.label == "claude")
        #expect(await eventually { agent.catalog?.session(Self.session(1))?.name == nil })

        store.rename(work.id, to: "Office")

        #expect(work.name == "Office")
        #expect(work.label == "Office")
        #expect(await eventually { agent.catalog?.workspace(Self.workspace(1))?.name == "Office" })

        // A tab within its workspace, and to another one.
        store.move([Listing.tab(3)], before: Listing.tab(1), in: work.id)

        #expect(work.tabs.map(\.id) == [3, 1, 2].map(Listing.tab))
        #expect(await eventually { agent.catalog?.sessions(in: Self.workspace(1)).map(\.id) == [3, 1, 2].map(Self.session) })

        store.move([Listing.tab(2)], before: Listing.tab(8), in: deploy.id)

        #expect(deploy.tabs.map(\.id) == [6, 7, 2, 8].map(Listing.tab))
        #expect(work.tabs.map(\.id) == [3, 1].map(Listing.tab))
        #expect(store.tab(Listing.tab(2))?.workspace == deploy.id)
        #expect(await eventually { agent.catalog?.sessions(in: Self.workspace(4)).map(\.id) == [6, 7, 2, 8].map(Self.session) })

        // A workspace out of its folder, to the end of the top level.
        store.move([.workspace(work.id)], before: nil, in: .topLevel(of: machine.id))

        #expect(machine.items?.last == .workspace(work))
        #expect(await eventually { agent.catalog?.workspace(Self.workspace(1))?.folder == nil })

        // A tab closed, after its question.
        let question = try #require(store.closingQuestion(for: Listing.tab(3)))

        #expect(question.tabs.map(\.id) == [Listing.tab(3)])
        #expect(question.workspace == nil)

        store.close(question)

        #expect(store.tab(Listing.tab(3)) == nil)
        #expect(work.tabs.map(\.id) == [Listing.tab(1)])
        #expect(await eventually { agent.catalog?.session(Self.session(3)) == nil })

        #expect(await eventually { store.state.changes.asked.isEmpty })
        #expect(store.failedChanges == nil)
        #expect(store.state.changes == ChangesState())

        // Nothing but the changes was asked, and no setting was told.
        #expect(changes.map(\.ask) == [
            CatalogRequest.renameWord, CatalogRequest.renameWord, CatalogRequest.renameWord,
            CatalogRequest.moveWord, CatalogRequest.moveWord, CatalogRequest.moveWord, CatalogRequest.closeWord,
        ])
        #expect(played.asked.allSatisfy { $0.settings == nil })
    }

    /// A workspace's look, and a folder made, filled, renamed and taken away: each is
    /// shown before its function returns and reaches the machine.
    @Test func looksAndFoldersReachTheMachine() async throws {
        let (store, machine) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))

        store.setIcon("star", of: work.id)
        store.setColor(.pink, of: work.id)

        #expect(work.icon == "star")
        #expect(work.color == .pink)
        #expect(await eventually {
            agent.catalog?.workspace(Self.workspace(1))?.icon == "star" && agent.catalog?.workspace(Self.workspace(1))?.color == "pink"
        })

        store.setIcon(nil, of: work.id)

        #expect(work.icon == nil)
        #expect(work.color == .pink)
        #expect(await eventually { agent.catalog?.workspace(Self.workspace(1))?.icon == nil })

        // A new folder can be moved to at once.
        let id = try #require(store.newFolder(on: machine.id, named: "Sites"))

        store.move([.workspace(work.id)], before: nil, in: .folder(id))

        let folder = try #require(machine.items?.compactMap { item -> WorkspaceFolder? in
            if case .folder(let folder) = item, folder.id == id {
                return folder
            }

            return nil
        }.first)

        #expect(folder.name == "Sites")
        #expect(folder.items == [.workspace(work)])
        #expect(await eventually { agent.catalog?.workspace(Self.workspace(1))?.folder == id.inCatalog })

        store.rename(id, to: "Pages")

        #expect(folder.name == "Pages")
        #expect(await eventually { agent.catalog?.folders.first { $0.id == id.inCatalog }?.name == "Pages" })

        // Its workspace stays when it goes.
        store.delete(id)

        #expect(machine.items?.last == .workspace(work))
        #expect(await eventually { agent.catalog?.folders.contains { $0.id == id.inCatalog } == false })
        #expect(agent.catalog?.workspace(Self.workspace(1)) != nil)
        #expect(store.failedChanges == nil)
    }

    @Test func aFolderThatIsNotMadeHasNoId() async throws {
        let (store, machine) = try await connected()

        #expect(store.newFolder(on: machine.id, named: "  ") == nil)
        #expect(store.failedChanges == nil)

        await leave(store)

        #expect(store.newFolder(on: machine.id, named: "Sites") == nil)
        #expect(store.failedChanges == Self.failed(.newFolder, "Sites", .notConnected))
    }

    // MARK: The machine takes no changes

    /// Nothing is asked of a machine that takes no changes: creating returns `nil`,
    /// and what was not asked is a failed change that was never sent.
    @Test func aMachineThatTakesNoChangesIsAskedNothing() async throws {
        let (store, machine) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))
        let build = try #require(store.tab(Listing.tab(1)))

        await leave(store)

        #expect(!machine.takesChanges)
        #expect(!work.takesChanges)
        #expect(!build.takesChanges)

        #expect(store.newTab(in: work.id) == nil)
        #expect(store.failedChanges == Self.failed(.newTab, "Work", .notConnected))

        // The notice stays as it is, and what fails meanwhile is the next one.
        #expect(store.newWorkspace(on: machine.id) == nil)

        store.rename(build.id, to: "x")

        #expect(store.failedChanges == Self.failed(.newTab, "Work", .notConnected))

        store.failedChanges = nil

        #expect(store.failedChanges == FailedChanges([
            FailedChange(id: 2, machine: Self.one, what: .newWorkspace, label: nil, why: .notConnected),
            FailedChange(id: 3, machine: Self.one, what: .rename, label: "build", why: .notConnected),
        ]))

        store.failedChanges = nil

        #expect(store.failedChanges == nil)
        #expect(work.tabs.count == 3)
        #expect(build.name == "build")

        await comeBack(to: store, machine)

        // Nothing of it was asked, then or at the return.
        #expect(changes.isEmpty)
        #expect(machine.takesChanges)
        #expect(work.takesChanges)
        #expect(build.takesChanges)
        #expect(store.newTab(in: work.id) != nil)
    }

    /// The address was a slip, or the machine was set up anew: the Zutto there knows nothing of the
    /// tab, which is no word about it. What was written is out of sight until the first is back.
    @Test func whatIsWrittenStaysWhenAnotherComputerIsAtTheMachinesNewAddress() async throws {
        let (store, machine) = try await connected()
        let tab = Listing.tab(2)

        func reach(_ host: String) async {
            #expect(store.change(machine.id, to: .sample(Listing.name, host: host)))
            #expect(await eventually { bench.ssh.held == 1 })
            bench.ssh.answer(.loggedIn)
            #expect(await eventually { machine.standing == .connected && machine.items != nil })
        }

        store.messages.write("a long text", with: [], in: tab)
        bench.agents["other.example"].agent.catalog = Catalog(id: "C0000000-0000-4000-8000-0000000000FF", revision: 3)

        await reach("other.example")

        #expect(store.tab(tab) == nil)
        #expect(store.messages.inField(of: tab)?.text == "a long text")

        await reach(Self.host)

        #expect(await eventually { store.tab(tab) != nil })
        #expect(store.messages.inField(of: tab)?.text == "a long text")

        // That one's own word counts.
        try await another(.close(id: 1, session: Self.session(2)))

        #expect(await eventually { store.tab(tab) == nil })
        #expect(store.messages.inField(of: tab) == nil)
    }

    /// The tab is out of sight at the tap, and its message is not forgotten before the machine says
    /// that the tab is gone.
    @Test func aTabWhoseClosingWasGivenUpHasItsMessage() async throws {
        let (store, machine) = try await connected()
        let tab = Listing.tab(2)
        let question = try #require(store.closingQuestion(for: tab))

        store.messages.write("a long text", with: [], in: tab)
        agent.answersChanges = false
        store.close(question)

        #expect(store.tab(tab) == nil)
        #expect(await eventually { changes.count == 1 })

        await leave(store)
        #expect(store.tab(tab) != nil)

        agent.answersChanges = true
        await comeBack(to: store, machine)

        #expect(await eventually { store.failedChanges != nil })
        #expect(store.tab(tab) != nil)
        #expect(store.messages.inField(of: tab)?.text == "a long text")
    }

    /// A photo comes from iCloud after another Zutto closed its tab: nobody sees that message, and nothing
    /// is kept of it.
    @Test func aFileThatIsReadyAfterItsTabWentIsNotKept() async throws {
        let (store, _) = try await connected()
        let tab = Listing.tab(2)

        store.messages.awaitFiles(true, in: tab)
        try await another(.close(id: 1, session: Self.session(2)))
        #expect(await eventually { store.tab(tab) == nil })

        // As `MessageDrafts.prepared` does it.
        let file = try store.messages.files.keep(Data("photo".utf8), id: UUID(), name: "a.png")

        store.messages.write("", with: [file], in: tab)
        store.messages.awaitFiles(false, in: tab)
        store.tryAgain(Listing.machine)

        #expect(await eventually { store.messages.inField(of: tab) == nil })
        #expect(!store.messages.files.has(file))
    }

    // MARK: Refused

    /// The agent refuses: the list goes back, and the notice has the agent's words.
    /// A new tab whose start is refused goes from the list, and its terminal says
    /// that it is gone.
    @Test func aNewTabTheAgentRefusesGoesFromTheListWithItsWords() async throws {
        let (store, _) = try await connected()
        let empty = try #require(store.workspace(Listing.workspace(3)))

        // The workspace was closed on the machine, of which the phone has not heard.
        unheard([.close(id: 0, workspace: Self.workspace(3))])

        let id = try #require(store.newTab(in: empty.id))
        let tab = try #require(store.tab(id))
        let terminal = store.terminal(for: id)

        #expect(empty.tabs == [tab])
        #expect(terminal.cover != .gone)

        #expect(await eventually { store.failedChanges != nil })
        #expect(store.failedChanges == Self.failed(.newTab, "Workspace 3", .refused(said: "no workspace \(Self.workspace(3))")))
        #expect(store.tab(id) == nil)
        #expect(terminal.cover == .gone)
        #expect(tab.phase == .starting)

        // The snapshot the refusal asks for settles the rest: the workspace went too.
        #expect(await eventually { store.workspace(Listing.workspace(3)) == nil })
        #expect(store.failedChanges?.changes.count == 1)
    }

    /// A workspace with its tab is two requests, and the 129th workspace has both
    /// refused: one change failed, with the first reason.
    @Test func severalRequestsOfOneTapFailAsOneChange() async throws {
        let (store, machine) = try await connected()

        unheard((1...124).map { .create(id: 0, CatalogWorkspace(id: Listing.id("AF", $0), number: 100 + $0)) })

        #expect(agent.catalog?.workspaces.count == CatalogLimits.workspaces)

        let id = try #require(store.newWorkspace(on: machine.id))

        #expect(store.tab(id) != nil)
        #expect(await eventually { store.failedChanges != nil && store.state.changes.asked.isEmpty })
        #expect(store.failedChanges == Self.failed(.newWorkspace, nil, .refused(said: "a catalog has at most 128 workspaces")))
        #expect(store.tab(id) == nil)
        #expect(changes.map(\.ask) == [CatalogRequest.createWord, CatalogRequest.createWord])
    }

    /// A start the agent refuses says so, and the tab is ended again.
    @Test func aStartTheAgentRefusesIsAFailedChange() async throws {
        let (store, _) = try await connected()
        let ended = try #require(store.tab(Listing.tab(4)))

        #expect(ended.phase == .ended(.lost))

        agent.answersChanges = false
        store.startAgain(ended.id)

        #expect(ended.phase == .starting)
        #expect(await eventually { changes.last?.ask == CatalogRequest.restartWord })

        agent.reply(.notApplicable(id: changes.last?.id, "the machine starts nothing now"))

        #expect(await eventually { store.failedChanges != nil })
        #expect(store.failedChanges == Self.failed(.startAgain, "Attic", .refused(said: "the machine starts nothing now")))
        #expect(ended.phase == .ended(.lost))

        // A tab that runs has nothing to start, and that is no failure.
        store.failedChanges = nil
        store.startAgain(Listing.tab(1))

        #expect(store.failedChanges == nil)
        #expect(changes.count == 1)
    }

    // MARK: No answer

    /// The connection goes before the answer: the change is shown on, and asked
    /// again with the same number once the agent is back.
    @Test func aChangeWhoseAnswerDidNotComeIsAskedAgainWithItsNumber() async throws {
        let (store, machine) = try await connected()
        let build = try #require(store.tab(Listing.tab(1)))

        agent.answersChanges = false
        store.rename(build.id, to: "kept")

        #expect(await eventually { changes.count == 1 })

        // The agent's connection ends, as when it hands over to a newer one.
        agent.end()

        #expect(await eventually { machine.standing == .updating })
        #expect(build.label == "kept")
        #expect(!build.takesChanges)
        #expect(store.failedChanges == nil)

        #expect(await eventually { bench.timing.waits.contains(.seconds(1)) })

        agent.answersChanges = true
        bench.timing.elapse(.seconds(1))

        #expect(await eventually { machine.standing == .connected && store.state.changes.asked.isEmpty })
        #expect(changes.count == 2)
        #expect(changes[0] == changes[1])
        #expect(agent.catalog?.session(Self.session(1))?.name == "kept")
        #expect(build.label == "kept")
        #expect(store.failedChanges == nil)
    }

    /// Leaving right after a tap gives up what was asked. Nothing is said until the
    /// machine's list is known again; then it failed, with no answer, as the list is
    /// without it.
    @Test func whatWasGivenUpByLeavingFailsOnceTheListIsKnownAgain() async throws {
        let (store, machine) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))

        agent.answersChanges = false

        let id = try #require(store.newTab(in: work.id))

        #expect(await eventually { changes.count == 1 })

        await leave(store)

        // The list is back to what the machine told, and nothing is said.
        #expect(store.tab(id) == nil)
        #expect(work.tabs.count == 3)
        #expect(store.failedChanges == nil)

        agent.answersChanges = true
        store.becameActive()

        #expect(await eventually { bench.ssh.held == 1 })
        #expect(store.failedChanges == nil)

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { store.failedChanges != nil })
        #expect(machine.standing == .connected)
        #expect(store.failedChanges == Self.failed(.newTab, "Work", .noAnswer))
        #expect(store.tab(id) == nil)

        // It is not asked again: after a while it is no longer what the person wants.
        #expect(changes.count == 1)
    }

    /// The machine made it after all, and only its answer was lost: nothing is
    /// said, and the list shows it.
    @Test func whatWasGivenUpAndMadeAfterAllIsNoFailure() async throws {
        let (store, machine) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))

        agent.answersChanges = false

        let id = try #require(store.newTab(in: work.id))
        let tab = try #require(store.tab(id))

        #expect(await eventually { changes.count == 1 })
        store.messages.write("a long text", with: [], in: id)

        await leave(store)

        #expect(store.tab(id) == nil)

        // What the phone asked reached the machine, which made it.
        unheard([changes[0]])

        agent.answersChanges = true

        await comeBack(to: store, machine)

        #expect(await eventually { store.tab(id) != nil && store.state.changes.asked.isEmpty })
        #expect(store.tab(id) === tab)
        #expect(tab.phase == .running)
        #expect(work.tabs.last === tab)
        #expect(store.failedChanges == nil)
        #expect(store.state.changes == ChangesState())
        #expect(store.messages.inField(of: id)?.text == "a long text")
    }

    /// A workspace closed and the app left halfway: the machine closed one tab and
    /// no more. One change failed, and the list shows what is left.
    @Test func aWorkspaceClosedHalfwayIsOneFailedChange() async throws {
        let (store, machine) = try await connected()
        let attic = try #require(store.workspace(Listing.workspace(2)))
        let question = try #require(store.closingQuestion(for: attic.id))

        agent.answersChanges = false
        store.close(question)

        #expect(store.workspace(attic.id) == nil)
        #expect(await eventually { changes.count == 3 })

        await leave(store)

        #expect(store.workspace(attic.id) === attic)
        #expect(store.failedChanges == nil)

        unheard([changes[0]])

        agent.answersChanges = true

        await comeBack(to: store, machine)

        #expect(await eventually { store.failedChanges != nil })
        #expect(store.failedChanges == Self.failed(.close, "Attic", .noAnswer))
        #expect(attic.tabs.map(\.id) == [Listing.tab(5)])
    }

    /// The same with an agent that tells a subscriber that comes back what it
    /// missed, and no snapshot: what the phone asked reached the machine while the
    /// phone was away, and is no failure; what did not reach it is.
    @Test func whatWasGivenUpIsHeldAgainstAReplayToo() async throws {
        let (store, machine) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))

        agent.replays = true
        agent.answersChanges = false

        let made = try #require(store.newTab(in: work.id))

        store.rename(Listing.tab(1), to: "never")

        #expect(await eventually { changes.count == 2 })

        await leave(store)

        #expect(store.tab(made) == nil)
        #expect(store.tab(Listing.tab(1))?.label == "build")

        // The new tab reaches the machine after all, the name does not.
        agent.answersChanges = true
        try await another(changes[0])

        await comeBack(to: store, machine)

        #expect(await eventually { store.tab(made) != nil && store.state.changes.asked.isEmpty })
        #expect(store.failedChanges == Self.failed(.rename, "build", .noAnswer))
        #expect(store.tab(made)?.phase == .running)

        // The agent told what was missed, from the revision the phone had.
        let subscribed = try #require(played.asked.last { $0.ask == CatalogRequest.subscribeWord })

        #expect(subscribed.since == 7)
        #expect(subscribed.catalogID == agent.catalog?.id)
        #expect(agent.catalog?.revision == 8)
    }

    /// The machine makes a new tab and cannot start its session: the tab is in the
    /// list, ended, and the notice is about a start that failed, with the tab's
    /// label, not about a tab that was not made.
    @Test func aNewTabWhoseSessionDoesNotStartIsThereAndSaidAsAFailedStart() async throws {
        let (store, _) = try await connected()
        let work = try #require(store.workspace(Listing.workspace(1)))

        agent.holderFailure = (69, "the session did not start")

        let id = try #require(store.newTab(in: work.id))
        let tab = try #require(store.tab(id))

        #expect(await eventually { store.failedChanges != nil })
        #expect(store.failedChanges == Self.failed(.start, Listing.name, .refused(said: "the session did not start")))
        #expect(await eventually { store.state.catalog?.machines[Self.one.catalog]?.isCatalogKnown == true })
        #expect(store.tab(id) === tab)
        #expect(tab.phase == .ended(.lost))
        #expect(work.tabs.last === tab)
        #expect(store.terminal(for: id).cover == .ended(.lost))

        // Started again once the machine can: the same tab, running.
        agent.holderFailure = nil
        store.failedChanges = nil
        store.startAgain(id)

        #expect(await eventually { tab.phase == .running })
        #expect(store.failedChanges == nil)

        // A workspace whose first tab does not start stays, with that tab.
        agent.holderFailure = (69, "")

        let second = try #require(store.newWorkspace(on: Self.one))

        #expect(await eventually { store.failedChanges != nil && store.state.changes.asked.isEmpty })
        #expect(store.failedChanges == Self.failed(.start, Listing.name, .refused(said: "status 69"), id: 2))
        #expect(store.tab(second)?.phase == .ended(.lost))
        #expect(changes.last?.ask == CatalogRequest.createWord)
    }

    // MARK: Closing

    /// A tab another Zutto opens in a workspace while the question about it stands
    /// survives the closing, and the workspace with it.
    @Test func aTabAnotherZuttoOpenedMeanwhileSurvivesTheClosing() async throws {
        let (store, _) = try await connected()
        let attic = try #require(store.workspace(Listing.workspace(2)))
        let question = try #require(store.closingQuestion(for: attic.id))

        #expect(question.tabs.map(\.id) == [4, 5].map(Listing.tab))
        #expect(question.workspace == ClosingQuestion.WorkspaceEntry(id: attic.id, label: "Attic"))
        #expect(question.needsAsking)

        try await another(.create(id: 1, session: Self.session(9), in: Self.workspace(2)))

        #expect(await eventually { attic.tabs.count == 3 })

        let theirs = try #require(store.tab(Listing.tab(9)))

        store.close(question)

        #expect(attic.tabs == [theirs])
        #expect(store.workspace(attic.id) === attic)

        #expect(await eventually { store.state.changes.asked.isEmpty })
        #expect(agent.catalog?.sessions(in: Self.workspace(2)).map(\.id) == [Self.session(9)])
        #expect(agent.catalog?.workspace(Self.workspace(2)) != nil)
        #expect(attic.tabs == [theirs])
        #expect(store.failedChanges == nil)

        // Each tab by itself, and then the workspace only if it is empty.
        let first: Int = changes.first?.id ?? 0

        let asked: [CatalogRequest] = [
            CatalogRequest.close(id: first, workspace: Self.workspace(2), session: Self.session(4)),
            CatalogRequest.close(id: first + 1, workspace: Self.workspace(2), session: Self.session(5)),
            CatalogRequest.close(id: first + 2, workspace: Self.workspace(2), onlyIfEmpty: true),
        ]

        #expect(changes == asked)
    }

    /// The same race the other way round: the other Zutto's tab comes after the
    /// tabs were asked to close and before the machine comes to the workspace.
    @Test func aTabThatComesWhileTheMachineClosesSurvivesToo() async throws {
        let (store, _) = try await connected()
        let attic = try #require(store.workspace(Listing.workspace(2)))
        let question = try #require(store.closingQuestion(for: attic.id))

        // The machine has the tab already, of which the phone has not heard.
        unheard([.create(id: 0, session: Self.session(9), in: Self.workspace(2))])

        store.close(question)

        #expect(store.workspace(attic.id) == nil)
        #expect(await eventually { store.state.changes.asked.isEmpty })
        #expect(agent.catalog?.sessions(in: Self.workspace(2)).map(\.id) == [Self.session(9)])
        #expect(store.failedChanges == nil)

        // The list shows what the machine has: the workspace, with the other Zutto's tab.
        #expect(await eventually { store.workspace(attic.id) === attic && attic.tabs.map(\.id) == [Listing.tab(9)] })
    }

    /// The last tab of a workspace: the question says that the workspace goes too,
    /// and it does.
    @Test func closingTheLastTabClosesItsWorkspace() async throws {
        let (store, machine) = try await connected()
        let attic = try #require(store.workspace(Listing.workspace(2)))
        let first = try #require(store.closingQuestion(for: Listing.tab(4)))

        // Not the last one, and ended: no question is needed, and the workspace stays.
        #expect(first.workspace == nil)
        #expect(!first.needsAsking)

        store.close(first)

        #expect(attic.tabs.map(\.id) == [Listing.tab(5)])
        #expect(await eventually { agent.catalog?.session(Self.session(4)) == nil })

        let last = try #require(store.closingQuestion(for: Listing.tab(5)))

        #expect(last.workspace == ClosingQuestion.WorkspaceEntry(id: attic.id, label: "/var/log"))
        #expect(last.needsAsking)

        store.close(last)

        #expect(store.tab(Listing.tab(5)) == nil)
        #expect(store.workspace(attic.id) == nil)
        #expect(machine.workspaces?.contains(attic) == false)
        #expect(await eventually { agent.catalog?.workspace(Self.workspace(2)) == nil })
        #expect(await eventually { store.state.changes.asked.isEmpty })
        #expect(store.failedChanges == nil)

        // What is gone has no question, and closing it again asks nothing.
        let asked = changes.count

        #expect(store.closingQuestion(for: Listing.tab(5)) == nil)
        #expect(store.closingQuestion(for: attic.id) == nil)

        store.close(last)

        #expect(changes.count == asked)
        #expect(store.failedChanges == nil)
    }

    // MARK: What a screen is told

    /// Whoever reads what failed is told when it changes, and not when a row does.
    @Test func whatFailedTellsWhoeverReadIt() async throws {
        let (store, _) = try await connected()
        let told = Told()

        func watch() {
            withObservationTracking {
                _ = store.failedChanges
            } onChange: {
                told.count += 1
            }
        }

        watch()
        store.rename(Listing.tab(1), to: "quiet")

        #expect(await eventually { agent.catalog?.session(Self.session(1))?.name == "quiet" })
        #expect(told.count == 0)

        store.rename(Listing.tab(99), to: "gone")

        #expect(told.count == 1)
        #expect(store.failedChanges == Self.failed(.rename, nil, .gone))

        watch()
        store.failedChanges = nil

        #expect(told.count == 2)
        #expect(store.failedChanges == nil)
    }

    /// Two failures that read the same are two notices: the second one waits
    /// behind the first, and is told when that one is put away, as another value.
    @Test func aSecondFailureThatReadsTheSameIsAnotherNotice() async throws {
        let (store, _) = try await connected()
        let told = Told()

        store.rename(Listing.tab(99), to: "gone")
        store.rename(Listing.tab(99), to: "gone")

        let first = try #require(store.failedChanges)

        #expect(first == Self.failed(.rename, nil, .gone))

        withObservationTracking {
            _ = store.failedChanges
        } onChange: {
            told.count += 1
        }

        store.failedChanges = nil

        let second = try #require(store.failedChanges)

        #expect(told.count == 1)
        #expect(second == Self.failed(.rename, nil, .gone, id: 2))
        #expect(second != first)
        #expect(second.id != first.id)

        store.failedChanges = nil

        #expect(store.failedChanges == nil)
    }

    private nonisolated final class Told: @unchecked Sendable {
        var count = 0
    }

    /// The sentences, for one change and for several.
    @Test func aFailedChangeHasASentence() {
        let refused = FailedChange(id: 1, machine: Self.one, what: .rename, label: "build", why: .refused(said: "no session"))
        let lost = FailedChange(id: 2, machine: Self.one, what: .newWorkspace, label: nil, why: .noAnswer)

        #expect(String(localized: refused.explanation) == "“build” was not renamed. Zutto on the machine refused it: “no session”.")
        #expect(String(localized: lost.explanation) == "No workspace was made. The connection was lost before the machine answered.")
        #expect(String(localized: FailedChanges([refused]).explanation) == String(localized: refused.explanation))
        #expect(String(localized: FailedChanges([refused, lost]).explanation) == "2 changes were not made.")

        // What is gone is said as the thing itself, where the sentence before names
        // it, or as the place it was to go to.
        func sentence(_ what: FailedChange.What, _ label: String?, _ why: FailedChange.Why) -> String {
            String(localized: FailedChange(id: 1, machine: Self.one, what: what, label: label, why: why).explanation)
        }

        #expect(sentence(.rename, "build", .gone) == "“build” was not renamed. It is not there any more.")
        #expect(sentence(.rename, nil, .gone) == "The name was not changed. What it was about is not there any more.")
        #expect(sentence(.move, "build", .placeGone) == "“build” was not moved. The place it was to go to is not there any more.")
        #expect(sentence(.newTab, nil, .placeGone) == "No tab was made. The place it was to go to is not there any more.")
        #expect(sentence(.move, "Infra", .intoItself) == "“Infra” was not moved. A folder cannot go into itself or into a folder inside it.")

        // A new tab without a title is called after its machine, so a start that
        // failed names no label.
        #expect(sentence(.start, "Studio", .refused(said: "no shell")) == "The new tab was made, and its session did not start. Zutto on the machine refused it: “no shell”.")
        #expect(sentence(.start, nil, .noAnswer) == sentence(.start, "Studio", .noAnswer))

        // Every kind and every reason has words of its own, with a label and without.
        let kinds: [FailedChange.What] = [.newTab, .newWorkspace, .newFolder, .rename, .look, .move, .close, .delete, .startAgain, .start]
        let reasons: [FailedChange.Why] = [.notConnected, .refused(said: "x"), .noAnswer, .gone, .placeGone, .otherMachine, .intoItself]
        var sentences: Set<String> = []

        for kind in kinds {
            for reason in reasons {
                for label in ["a tab", nil] {
                    sentences.insert(String(localized: FailedChange(id: 1, machine: Self.one, what: kind, label: label, why: reason).explanation))
                }
            }
        }

        // But a start that failed, which names no label: its two are one, unless
        // the reason itself goes by the label, as what is gone does.
        #expect(sentences.count == kinds.count * reasons.count * 2 - (reasons.count - 1))
        #expect(sentences.allSatisfy { $0.hasSuffix(".") && !$0.contains("%") })
    }
}
