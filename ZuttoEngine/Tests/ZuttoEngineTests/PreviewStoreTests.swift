//
//  PreviewStoreTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine
import ZuttoProtocol
import ZuttoSSH

/// Every function of the store does in a made-up store what it does for real: what
/// the person changes is in the list when the function returns, the played machine's
/// agent applies it, and what a machine refuses comes back with its notice.
///
/// One at a time: a made-up store's handlers settle over many turns of the main
/// actor, and many of them at once would keep it from the tests that wait by the
/// system's time.
@MainActor
@Suite(.serialized)
struct PreviewStoreTests {
    private let store = ZuttoStore.preview()

    private var world: PlayedWorld {
        get throws {
            try #require(store.director?.world)
        }
    }

    private var workshop: Machine {
        get throws {
            try #require(store.machines.first)
        }
    }

    private var storefront: Workspace {
        get throws {
            let machine = try workshop

            return try #require(machine.workspaces?.first)
        }
    }

    /// The played agent of the first machine, as it is once everything is settled.
    private func settledAgent() async throws -> PlayedZutto {
        await store.director?.settle()

        let world = try world

        return try #require(world.machines.first?.agent)
    }

    @Test
    func aNewTabIsThereAtOnceAndOnTheMachine() async throws {
        let workspace = try storefront
        let id = try #require(store.newTab(in: workspace.id, startingIn: "/home/kim/work"))

        #expect(workspace.tabs.last?.id == id)
        #expect(store.tab(id) != nil)

        let agent = try await settledAgent()

        // Beside every other test the machine may need longer than `settle` waits.
        #expect(await eventually {
            agent.catalog.sessions.contains { $0.id == id.session && $0.directory == "/home/kim/work" }
        })
        #expect(await eventually { store.tab(id)?.phase == .running })
        #expect(store.failedChanges == nil)
    }

    @Test
    func aNewWorkspaceComesWithItsTab() async throws {
        let machine = try workshop
        let id = try #require(store.newWorkspace(on: machine.id))
        let tab = try #require(store.tab(id))

        #expect(machine.workspaces?.last?.id == tab.workspace)
        #expect(machine.workspaces?.count == 6)

        let agent = try await settledAgent()

        #expect(agent.catalog.workspaces.count == 6)
        #expect(agent.catalog.sessions.contains { $0.id == id.session })
    }

    @Test
    func aNameIsShownAtOnceAndKeptByTheMachine() async throws {
        let workspace = try storefront
        let tab = try #require(workspace.tabs.first)

        store.rename(tab.id, to: "the coupon")
        store.rename(workspace.id, to: "Shop")

        #expect(tab.label == "the coupon")
        #expect(tab.name == "the coupon")
        #expect(workspace.label == "Shop")

        let agent = try await settledAgent()

        #expect(agent.catalog.sessions.first { $0.id == tab.id.session }?.name == "the coupon")
        #expect(agent.catalog.workspaces.first?.name == "Shop")

        // An empty name gives the automatic one back.
        store.rename(tab.id, to: "")

        #expect(tab.label == "claude")
        #expect(tab.name == nil)
    }

    @Test
    func aTabMovesWithinItsWorkspaceAndIntoAnother() async throws {
        let machine = try workshop
        let workspace = try storefront
        let other = try #require(machine.workspaces?.last)
        let tabs = workspace.tabs

        store.move([tabs[2].id], before: tabs[0].id, in: workspace.id)

        #expect(workspace.tabs.map(\.id) == [tabs[2].id, tabs[0].id, tabs[1].id])

        store.move([tabs[1].id], before: nil, in: other.id)

        #expect(workspace.tabs.count == 2)
        #expect(other.tabs.last?.id == tabs[1].id)
        #expect(tabs[1].workspace == other.id)

        let agent = try await settledAgent()
        let there = agent.catalog.sessions.filter { $0.workspace == workspace.id.id.inCatalog }.map(\.id)

        #expect(there == [tabs[2].id.session, tabs[0].id.session])
        #expect(store.failedChanges == nil)
    }

    @Test
    func aWorkspaceMovesIntoAFolder() async throws {
        let machine = try workshop
        let workspace = try storefront

        let folder = try #require(machine.items?.compactMap { item -> WorkspaceFolder? in
            if case .folder(let folder) = item {
                return folder
            }

            return nil
        }.first)

        store.move([.workspace(workspace.id)], before: nil, in: .folder(folder.id))

        #expect(folder.items.last?.id == .workspace(workspace.id))
        #expect(machine.items?.contains { $0.id == .workspace(workspace.id) } == false)

        let agent = try await settledAgent()

        #expect(agent.catalog.workspaces.first { $0.id == workspace.id.id.inCatalog }?.folder == folder.id.id.inCatalog)
    }

    @Test
    func closingAsksWhatRunsAndThenClosesIt() async throws {
        let workspace = try storefront
        let tab = try #require(workspace.tabs.first)
        let question = try #require(store.closingQuestion(for: tab.id))

        #expect(question.needsAsking)
        #expect(question.tabs.map(\.running) == [.program("claude")])

        store.close(question)

        #expect(store.tab(tab.id) == nil)
        #expect(workspace.tabs.count == 2)

        // A workspace is closed tab by tab, and then goes.
        let whole = try #require(store.closingQuestion(for: workspace.id))

        #expect(whole.tabs.count == 2)

        store.close(whole)

        let agent = try await settledAgent()

        #expect(store.workspace(workspace.id) == nil)
        #expect(!agent.catalog.workspaces.contains { $0.id == workspace.id.id.inCatalog })
        #expect(!agent.catalog.sessions.contains { $0.workspace == workspace.id.id.inCatalog })
        #expect(store.failedChanges == nil)
    }

    /// A shell at its prompt closes without a word, but not with what was written for it.
    @Test
    func closingAsksAboutAMessageThatWasNotSent() async throws {
        let storefront = try storefront
        let shell = try #require(storefront.tabs.last)

        #expect(store.closingQuestion(for: shell.id)?.needsAsking == false)

        store.messages.write("  ", with: [], in: shell.id)
        #expect(store.closingQuestion(for: shell.id)?.needsAsking == false)

        store.messages.write("make", with: [], in: shell.id)

        let question = try #require(store.closingQuestion(for: shell.id))

        #expect(question.needsAsking && question.hasUnsentMessage && !question.endsPrograms)
        #expect(store.closingQuestion(for: storefront.id)?.hasUnsentMessage == true)
        #expect(store.messages.hasUnsent(on: shell.id.machine))
        #expect(!store.messages.hasUnsent(on: store.machines[1].id))

        store.messages.write("", with: [], in: shell.id)
        #expect(store.closingQuestion(for: shell.id)?.needsAsking == false)
        #expect(!store.messages.hasUnsent(on: shell.id.machine))
    }

    /// A photo that is being made ready stands in the field and is in no message yet, and a message in doubt waits
    /// for it: either was gone without a word.
    @Test
    func closingAsksAboutAFileThatIsNotReadyAndAboutWhatWaitsForIt() throws {
        let shell = try #require(try storefront.tabs.last)

        store.messages.awaitFiles(true, in: shell.id)
        #expect(store.messages.inField(of: shell.id) == nil)
        #expect(store.closingQuestion(for: shell.id)?.hasUnsentMessage == true)
        #expect(store.messages.hasUnsent(on: shell.id.machine))

        store.messages.doubted([store.messages.handOver("make", in: shell.id)])
        #expect(store.closingQuestion(for: shell.id)?.hasUnsentMessage == true)

        // It counts by itself, too.
        store.messages.awaitFiles(false, in: shell.id)
        #expect(store.closingQuestion(for: shell.id)?.hasUnsentMessage == true)
        #expect(store.messages.hasUnsent(on: shell.id.machine))

        let other = try #require(try storefront.tabs.first)

        #expect(store.closingQuestion(for: other.id)?.hasUnsentMessage == false)
    }

    @Test
    func anEndedTabIsStartedAgain() async throws {
        let machine = try workshop
        let ended = try #require(machine.workspaces?.flatMap { $0.tabs }.first { $0.phase == .ended(.lost) })

        // Closing what has ended needs no question.
        #expect(store.closingQuestion(for: ended.id)?.needsAsking == false)

        store.startAgain(ended.id)

        let agent = try await settledAgent()

        #expect(ended.phase == .running)
        #expect(agent.catalog.sessions.first { $0.id == ended.id.session }?.state == CatalogSessionState.running)
    }

    @Test
    func aRefusedChangeGoesBackAndIsSaid() async throws {
        let workspace = try storefront
        let tab = try #require(workspace.tabs.first)

        store.director?.refuseNextChange(saying: "a catalog has at most 256 sessions")

        let id = try #require(store.newTab(in: workspace.id))

        #expect(workspace.tabs.count == 4)

        await store.director?.settle()

        #expect(workspace.tabs.count == 3)
        #expect(store.tab(id) == nil)
        #expect(store.failedChanges?.changes.map(\.what) == [.newTab])
        #expect(store.failedChanges?.changes.first?.why == .refused(said: "a catalog has at most 256 sessions"))

        // The dots are as they were: the machine tells them again with its list.
        #expect(tab.signal == .needsYou)
        #expect(workspace.tabs.map(\.label) == ["claude", "npm run dev", "zsh"])

        store.failedChanges = nil

        #expect(store.failedChanges == nil)

        // Only the next change was refused.
        store.rename(tab.id, to: "again")

        let agent = try await settledAgent()

        #expect(agent.catalog.sessions.first { $0.id == tab.id.session }?.name == "again")
        #expect(store.failedChanges == nil)
    }

    @Test
    func aChangeOnAMachineThatIsNotConnectedFailsAtOnce() throws {
        let laptop = try #require(store.machines.last)
        let workspace = try #require(laptop.workspaces?.first)

        #expect(!workspace.takesChanges)
        #expect(store.newTab(in: workspace.id) == nil)
        #expect(store.failedChanges?.changes.first?.why == .notConnected)
    }

    @Test
    func tryingAgainAsksThePlayedMachineAgain() async throws {
        let refused = ZuttoStore.preview(.loginRefused)
        let world = try #require(refused.director?.world)
        let machine = try #require(refused.machines.first)

        await refused.director?.settle()

        let asked = world.ssh.asked

        refused.tryAgain(machine.id)
        await refused.director?.settle()

        #expect(world.ssh.asked == asked + 1)

        guard case .troubled(let trouble) = machine.standing else {
            Issue.record("the machine stands as \(machine.standing)")

            return
        }

        #expect(trouble.kind == .loginRefused)
    }

    /// Pulled down, the list returns: at once where every machine answers, and
    /// after its five seconds where one stays connecting, which are skipped here.
    @Test
    func refreshReturns() async throws {
        let quiet = ZuttoStore.preview(.quiet)

        await quiet.director?.settle()
        await quiet.refresh()

        #expect(quiet.machines.first?.standing == .connected)

        let refreshing = Task {
            await store.refresh()
        }

        await store.director?.settle()
        store.director?.pass(ZuttoStore.refreshLimit + .seconds(1))
        await refreshing.value

        #expect(store.machines.map(\.standing).first == .connected)
        #expect(store.machines[1].standing == .connecting(.reaching))
    }

    @Test
    func trustingAHostKeyConnects() async throws {
        let unknown = ZuttoStore.preview(.hostKeyUnknown)
        let machine = try #require(unknown.machines.first)
        let question = try #require(machine.hostKeyQuestion)

        unknown.trust(question)

        #expect(await eventually { machine.standing == .connected })
        #expect(machine.hostKey == question.shown)
        #expect(machine.hostKeyQuestion == nil)
        #expect(machine.items != nil)
    }

    private static func kind(of machine: Machine) -> Trouble.Kind? {
        if case .troubled(let trouble) = machine.standing {
            return trouble.kind
        }

        return nil
    }

    private static func draft(_ name: String) -> MachineDraft {
        var draft = MachineDraft()

        draft.name = name
        draft.host = name.lowercased() + ".example"
        draft.user = "kim"

        return draft
    }

    @Test
    func anAddedMachineConnectsAsOneWhoseKeyWasTrustedBefore() async throws {
        let store = ZuttoStore.preview([], adding: .connects)
        let id = try #require(store.addAndSave(Self.draft("Attic")))
        let machine = try #require(store.machine(id))

        #expect(store.machines.count == 1)
        #expect(machine.standing == .connecting(.reaching))
        #expect(await eventually { machine.standing == .connected })
        #expect(machine.hostKey != nil)
        #expect(machine.workspaces?.count == 1)

        // It takes changes as any.
        let workspace = try #require(machine.workspaces?.first)
        let tab = try #require(store.newTab(in: workspace.id))

        await store.director?.settle()

        #expect(store.tab(tab)?.phase == .running)
    }

    @Test
    func anAddedMachineAsksForItsHostKeyThenConnectsOrRefuses() async throws {
        // As every real machine that is added first, where nothing else is said.
        let askedID = try #require(store.addAndSave(Self.draft("Attic")))
        let asked = try #require(store.machine(askedID))

        #expect(await eventually { asked.hostKeyQuestion != nil })

        store.trust(try #require(asked.hostKeyQuestion))

        #expect(await eventually { asked.standing == .connected })

        let refusing = ZuttoStore.preview([], adding: .refusesKey)
        let refusedID = try #require(refusing.addAndSave(Self.draft("Attic")))
        let refused = try #require(refusing.machine(refusedID))

        #expect(await eventually { refused.hostKeyQuestion != nil })

        refusing.trust(try #require(refused.hostKeyQuestion))

        #expect(await eventually { Self.kind(of: refused) == .loginRefused })

        let waiting = ZuttoStore.preview([], adding: .staysConnecting)
        let heldID = try #require(waiting.addAndSave(Self.draft("Attic")))
        let held = try #require(waiting.machine(heldID))

        await waiting.director?.settle()

        #expect(held.standing == .connecting(.reaching))
    }

    @Test
    func aMachineIsChangedAndRemoved() async throws {
        let machine = try workshop
        var draft = MachineDraft(machine)

        draft.name = "Bench"

        #expect(store.change(machine.id, to: draft))
        #expect(machine.name == "Bench")
        #expect(machine.standing == .connected)

        store.remove(machine.id)

        #expect(store.machines.count == 2)
        #expect(store.machine(machine.id) == nil)

        await store.director?.settle()

        #expect(store.disagreements == [])
    }

    /// There is one machine at a host, whatever number of times it was listed: added
    /// again, it has the list it had when it was removed, and takes changes.
    @Test
    func aMachineAddedAgainAtItsHostHasTheListItHad() async throws {
        let machine = try workshop
        let draft = MachineDraft(machine)

        store.rename(try storefront.id, to: "Shop")

        let agent = try await settledAgent()

        store.remove(machine.id)

        let id = try #require(store.addAndSave(draft))
        let again = try #require(store.machine(id))

        #expect(await eventually { again.hostKeyQuestion != nil })

        store.trust(try #require(again.hostKeyQuestion))

        #expect(await eventually { again.standing == .connected })
        #expect(again.workspaces?.count == 5)
        #expect(again.workspaces?.first?.label == "Shop")

        let workspace = try #require(again.workspaces?.first)
        let tab = try #require(store.newTab(in: workspace.id))

        await store.director?.settle()

        #expect(store.tab(tab)?.phase == .running)
        #expect(agent.catalog.sessions.contains { $0.id == tab.session })
        #expect(try world.machines.count == 3)
        #expect(store.disagreements == [])
    }

    /// Listed for another user too, it is one machine under two names, and both
    /// show what either changes.
    @Test
    func aMachineAddedUnderASecondNameIsTheSameMachine() async throws {
        let machine = try workshop
        var draft = MachineDraft(machine)

        draft.name = "Bench"
        draft.user = "robin"

        let id = try #require(store.addAndSave(draft))
        let second = try #require(store.machine(id))

        #expect(await eventually { second.standing == .connected && second.workspaces?.count == 5 })
        #expect(second.sameAs == machine.id)

        store.rename(try storefront.id, to: "Shop")

        #expect(await eventually { second.workspaces?.first?.label == "Shop" })
        #expect(machine.standing == .connected)
        #expect(store.disagreements == [])
    }

    /// A made-up store is one, and says so; no other has a director or says it.
    @Test
    func aMadeUpStoreSaysThatItIsOne() {
        #expect(store.isMadeUp)
        #expect(store.director != nil)
        #expect(ZuttoStore.preview().director !== store.director)

        let other = ZuttoStore(services: Bench().services)

        #expect(!other.isMadeUp)
        #expect(other.director == nil)
    }

    /// Each redraw of a preview makes a store anew: one that nobody holds any more
    /// goes, with everything that was played for it, also where a machine still
    /// waits for an answer.
    @Test(arguments: [PreviewScene.everyday, .troubles])
    func aStoreNobodyHoldsGoesAway(_ scene: PreviewScene) async throws {
        weak var store: ZuttoStore?
        weak var world: PlayedWorld?
        weak var agent: PlayedZutto?

        func look() async {
            let shown = ZuttoStore.preview(scene)

            store = shown
            world = shown.director?.world
            agent = world?.machines.first?.agent

            await shown.director?.settle()

            #expect(world != nil && agent != nil)
        }

        await look()

        #expect(await eventually { store == nil }, "\(scene): the store is still there")
        #expect(await eventually { world == nil }, "\(scene): what played its machines is still there")
        #expect(await eventually { agent == nil }, "\(scene): a played agent is still there")
    }
}
