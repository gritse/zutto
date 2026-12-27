//
//  SavedListTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// A machine's list as this phone keeps it between two runs: it is shown until the
/// machine tells its list, which is asked for whole, and it goes with the machine.
@MainActor
@Suite(.timeLimit(.minutes(2)))
struct SavedListTests {
    private static let host = "workshop.example"
    private static let workspace = Bench.id(70).uuidString
    private static let session = Bench.id(71).uuidString

    private let bench = Bench()

    /// A run in which the machine told a list with one workspace, in which Claude Code
    /// waits for the person.
    private func firstRun() async throws -> (store: ZuttoStore, machine: Machine) {
        let agent = bench.agents[Self.host].agent

        agent.catalog = Catalog(
            id: "C0000000-0000-4000-8000-000000000001",
            revision: 7,
            workspaces: [CatalogWorkspace(id: Self.workspace, number: 1)],
            sessions: [CatalogSession(id: Self.session, socket: "/tmp/s", workspace: Self.workspace, directory: "/srv")]
        )
        agent.statuses = [Self.session: [CatalogProgramStatus(id: "", state: "blocked", app: ProgramStatus.claudeCodeName)]]
        agent.titles = [Self.session: "Fix the roof"]

        let store = await bench.store()
        let id = try #require(store.addAndSave(.sample(host: Self.host)))
        let machine = try #require(store.machine(id))

        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected && machine.items != nil })

        return (store, machine)
    }

    /// Another run on what the first one kept.
    private func nextBench() -> Bench {
        let next = Bench(files: bench.files.files)

        next.files.lists = bench.files.lists

        return next
    }

    @Test func aListIsShownInTheNextRunWithoutItsSignals() async throws {
        let (store, machine) = try await firstRun()

        #expect(machine.workspaces?.first?.signal == .needsYou)
        #expect(!machine.isListFromBefore)
        #expect(store.counts.tabs == 1)

        let next = nextBench().madeStore()
        let saved = try #require(next.machines.first)

        #expect(saved.isListFromBefore)
        #expect(saved.workspaces?.map(\.label) == ["Fix the roof"])
        #expect(saved.workspaces?.first?.runsClaudeCode == true)
        #expect(saved.workspaces?.first?.signal == .idle)
        #expect(!saved.takesChanges)
        #expect(next.counts.tabs == 0)
        #expect(next.tabsWithNews.isEmpty)
    }

    @Test func theMachineIsAskedForItsWholeListAndThatTakesTheSavedOnesPlace() async throws {
        _ = try await firstRun()

        let bench = nextBench()
        let agent = bench.agents[Self.host]

        agent.agent.catalog = Catalog(id: "C0000000-0000-4000-8000-000000000001", revision: 7)

        let store = await bench.store()
        let machine = try #require(store.machines.first)

        #expect(machine.workspaces?.count == 1)
        #expect(await eventually { bench.ssh.held == 1 })

        bench.ssh.answer(.loggedIn)

        #expect(await eventually { machine.standing == .connected })
        #expect(agent.asked.first?.since == 0)
        #expect(!machine.isListFromBefore)
        #expect(machine.workspaces?.isEmpty == true)
    }

    @Test func aListGoesWithItsMachine() async throws {
        let (store, machine) = try await firstRun()

        #expect(bench.files.lists[machine.id] != nil)

        store.remove(machine.id)

        #expect(bench.files.lists.isEmpty)
    }

    @Test func aListGoesWhenItsMachineIsReachedElsewhere() async throws {
        let (store, machine) = try await firstRun()

        #expect(store.change(machine.id, to: .sample(host: "elsewhere.example")))
        #expect(bench.files.lists.isEmpty)
        #expect(machine.items == nil)
    }

    @Test(arguments: ["", "{", #"{"format":1}"#, #"{"format":2}"#])
    func aListThatCannotBeReadIsNone(text: String) async throws {
        let (_, machine) = try await firstRun()
        let bench = nextBench()

        bench.files.lists[machine.id] = Data(text.utf8)

        let store = bench.madeStore()

        #expect(store.storage == .ready)
        #expect(store.machines.first?.items == nil)
        #expect(store.machines.first?.isListFromBefore == false)
    }
}
