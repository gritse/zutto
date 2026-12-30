//
//  ListedMachineStoreTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The store with a Mac in the list, whose agent a fake plays: its handler is made on
/// the first effect for it and dropped when its connection ends, a tab of it attaches
/// by its socket, and quitting ends every catalog's connection.
@Suite(.serialized)
@MainActor
struct ListedMachineStoreTests {
    private typealias M = ListedMachineSamples

    private let sessions = FakeTerminalSessions()
    private let remotes = FakeRemoteMachinesLoader()
    private let connections = FakeRemoteConnections()
    private let store: WorkspacesStore

    /// The agents made for the Mac, in order.
    private final class Made {
        var agents: [FakeAgentChannel] = []
    }

    private let made = Made()
    private let timing = FakeRetryTiming()

    init() {
        let made = made

        store = WorkspacesStore(
            sessions: sessions,
            configLoader: FixedConfigLoader(config: .inAppView),
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: FakeUserPresence(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: remotes,
            remoteConnections: connections,
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in
                let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))

                made.agents.append(agent)

                return agent
            },
            updates: FakeAppUpdates(),
            retryTiming: timing,
            searchDelay: nil
        )

        remotes.list = RemoteMachineList(machines: [M.work])
    }

    private func appearWithTheMacReady() async {
        store.appear()

        await waitUntil(timeout: .seconds(30)) { store.state.catalog.machines[M.mac]?.phase == .ready }
    }

    /// The selected tab of the Mac, shown and attached.
    private func attachedTab() async throws -> WorkspaceTab.ID {
        await appearWithTheMacReady()

        let workspace = try #require(store.state.workspaces.first { $0.machine == M.work.id })
        let tab = try #require(workspace.selectedTab)

        store.send(.selectWorkspace(workspace.id))
        sessions.onEvent(tab, .attached(title: nil, status: nil))

        return tab
    }

    @Test func anImagePastedIntoATabOfTheMacIsKeptThereAndItsPathPasted() async throws {
        let tab = try await attachedTab()
        let shot = "/Users/me/Desktop/shot.png"

        sessions.onImagesPasted(tab, .files([shot]), .commandV)

        #expect(store.shownPanes?.panes.first?.imagePasteNote == .sending(machine: M.work.name, count: 1))

        await waitUntil(timeout: .seconds(30)) { sessions.calls.contains(.paste(tab, text: "/tmp/zutto-images-501/\(M.work.name)-1.png")) }

        #expect(connections.calls.contains(.stage([.file(path: shot)], M.work)))
        #expect(store.shownPanes?.panes.first?.imagePasteNote == nil)
    }

    @Test func anImageTheMacDidNotKeepPastesNothingAndTheTabSaysWhy() async throws {
        let tab = try await attachedTab()

        connections.stagingFailures[M.work.id] = .failed(reason: "no space left on device")
        sessions.onImagesPasted(tab, .files(["/Users/me/shot.png"]), .commandV)

        await waitUntil(timeout: .seconds(30)) { store.shownPanes?.panes.first?.imagePasteNote?.isSending == false }

        #expect(store.shownPanes?.panes.first?.imagePasteNote == .failed(.failed(reason: "no space left on device"), machine: M.work.name, count: 1))
        #expect(!sessions.calls.contains { if case .paste = $0 { true } else { false } })
    }

    @Test func controlVGoesToAProgramThatIsNotClaudeCode() async throws {
        let tab = try await attachedTab()

        sessions.onImagesPasted(tab, .files(["/Users/me/shot.png"]), .controlV)

        #expect(sessions.calls.last == .type(tab, text: "\u{16}"))
        #expect(!connections.calls.contains { if case .stage = $0 { true } else { false } })
        #expect(store.shownPanes?.panes.first?.imagePasteNote == nil)
    }

    @Test func pathsATabWithoutATerminalCannotTakeAreSaid() async throws {
        let tab = try await attachedTab()

        sessions.withoutTerminal = [tab]
        sessions.onImagesPasted(tab, .files(["/Users/me/shot.png"]), .commandV)

        await waitUntil(timeout: .seconds(30)) { store.shownPanes?.panes.first?.imagePasteNote == .notPasted(machine: M.work.name) }
    }

    @Test func aTabOfTheMacAttachesByTheSocketItsAgentTold() async throws {
        await appearWithTheMacReady()

        let workspace = try #require(store.state.workspaces.first { $0.machine == M.work.id })
        let tab = try #require(workspace.selectedTab)

        store.send(.selectWorkspace(workspace.id))

        #expect(sessions.calls.contains(.attach(tab, socket: CatalogSamples.session.socket, on: M.work)))
        #expect(!sessions.calls.contains { if case .rejoin = $0 { true } else { false } })
    }

    /// The Mac slept, and the connection did not survive it: the store's handler looks by
    /// itself, the tab takes no typing after a second, and a new connection is made. The
    /// agent answers before, and the tab goes on.
    @Test(arguments: [true, false])
    func aSleepHasTheConnectionLookedAt(answersLate: Bool) async throws {
        let tab = try await attachedTab()
        let agent = try #require(made.agents.first)

        agent.answersPings = false
        await waitUntil(timeout: .seconds(30)) { timing.waiting >= 2 }

        timing.elapse(.seconds(600))
        await waitUntil(timeout: .seconds(30)) { agent.sent.last?.id == CatalogOwnID.firstCheck }
        await timePasses { sessions.calls.last == .refuseTyping(tab) }

        #expect(sessions.calls.last == .refuseTyping(tab))

        if answersLate {
            agent.tell(.status([:], windows: [:]))
            await waitUntil(timeout: .seconds(30)) { sessions.calls.last == .takeTyping(tab) }

            #expect(sessions.calls.last == .takeTyping(tab))
            #expect(agent.connects == 1)
        } else {
            await timePasses { agent.connects == 2 }

            #expect(agent.givenUpAsDead == 1)
            #expect(agent.connects == 2)
        }
    }

    /// Awake for three minutes with nothing happening at all, the window having told a Linux
    /// machine its settings, as it does when it connects: both machines' connections stay,
    /// and their tabs are left alone.
    @Test func anIdleWindowKeepsItsConnectionsAndLeavesItsTabsAlone() async {
        await appearWithTwoReady()

        let calls = sessions.calls

        #expect(made.agents.count == 2)
        #expect(made.agents.contains { $0.sent.contains { $0.id == MachineCatalog.settingsID } })

        // Each of the two handlers takes a turn every second and a quarter. The time moves
        // on only once both wait for their next: a turn that was missed would be a sleep.
        let turn = Duration.milliseconds(1250)

        await waitUntil(timeout: .seconds(30)) { timing.waits.count { $0 == turn } >= 2 }

        for _ in 0..<144 {
            let turns = timing.waits.count { $0 == turn }

            timing.elapse(turn)
            await waitUntil(timeout: .seconds(30)) { timing.waits.count { $0 == turn } >= turns + 2 }
        }

        #expect(made.agents.count == 2)
        #expect(made.agents.allSatisfy { $0.connects == 1 && $0.givenUp + $0.givenUpAsDead == 0 })
        #expect(made.agents.allSatisfy { agent in agent.sent.contains { $0.id == CatalogOwnID.ping } })
        #expect(made.agents.allSatisfy { agent in !agent.sent.contains { ($0.id ?? 0) <= CatalogOwnID.firstCheck } })
        #expect(sessions.calls == calls)
        #expect(store.state.catalog.machines[M.mac]?.phase == .ready)
    }

    /// Moves the time on in small steps, each of which the waits take before the next,
    /// until this is so.
    private func timePasses(until isSo: () -> Bool) async {
        for _ in 0..<60 where !isSo() {
            timing.elapse(.milliseconds(250))
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    /// Switched off, the Mac's connection ends and its handler goes: switched on
    /// again, a new connection is made.
    @Test func aMacSwitchedOffEndsItsConnectionAndOnAgainMakesANewOne() async throws {
        await appearWithTheMacReady()

        let first = try #require(made.agents.first)

        store.send(.remotes(.loaded(RemoteMachineList(machines: [.sampleMac(isEnabled: false)]))))

        #expect(!first.isConnected)

        store.send(.remotes(.loaded(RemoteMachineList(machines: [M.work]))))

        await waitUntil(timeout: .seconds(30)) { store.state.catalog.machines[M.mac]?.phase == .ready }

        #expect(made.agents.count == 2)
        #expect(made.agents.last?.isConnected == true)
    }

    /// Two machines in the list, both connected.
    private func appearWithTwoReady() async {
        remotes.list = RemoteMachineList(machines: [M.work, .sample(name: "Other")])

        await appearWithTheMacReady()
        await waitUntil(timeout: .seconds(30)) { store.state.catalog.machines[.machine("Other")]?.phase == .ready }
    }

    /// After an update of the machine's program: a new connection to the agent, and the
    /// machine's tabs, the selection and the shared connection as they were.
    @Test func reconnectOnAConnectedMachineConnectsAnewAndKeepsItsTabs() async throws {
        let tab = try await attachedTab()
        let before = store.state.workspaces
        let selection = store.state.selection
        let calls = sessions.calls

        try #require(made.agents.count == 1)
        store.send(.machine(.machine(M.work.id), .reconnect))

        #expect(store.state.workspaces == before)
        #expect(!made.agents[0].isConnected)

        await waitUntil(timeout: .seconds(30)) { store.state.catalog.machines[M.mac]?.phase == .ready }

        #expect(made.agents.count == 2)
        #expect(made.agents.last?.isConnected == true)
        #expect(store.state.workspaces == before)
        #expect(store.state.selection == selection)
        #expect(store.state.selectedWorkspace?.selectedTab == tab)
        #expect(sessions.calls == calls)
        #expect(!connections.calls.contains(.disconnect(M.work)))
    }

    /// Disable goes through the file: the machine's workspaces leave the window, the one
    /// before is selected again, and the other machine notices nothing.
    @Test func aMachineDisabledOnItsHeaderGoesAndTheOtherStaysConnected() async throws {
        await appearWithTwoReady()

        let first = try #require(made.agents.first)
        let second = try #require(made.agents.last)
        let before = store.state.selection
        let asked = second.sent.count
        let workspace = try #require(store.state.workspaces.first { $0.machine == M.work.id })

        store.send(.selectWorkspace(workspace.id))
        store.send(.machine(.machine(M.work.id), .disable))

        #expect(remotes.edits == [.change(M.work.id, MachineChange(isEnabled: false))])
        #expect(store.state.remotes.machines.map(\.isEnabled) == [false, true])
        #expect(store.state.sidebarSections.map(\.id) == [.thisMac, .machine("Other")])
        #expect(store.state.selection == before)
        #expect(!first.isConnected)
        #expect(second.isConnected)
        #expect(second.sent.count == asked)
        #expect(made.agents.count == 2)
        #expect(connections.calls.contains(.disconnect(M.work)))
        #expect(!connections.calls.contains(.disconnect(.sample(name: "Other"))))
    }

    /// The row shows what the file says, also after a write that failed.
    @Test func disableAndEnableInTheSettingsSwitchTheMachineOffAndOn() async throws {
        await appearWithTheMacReady()
        store.send(.settings(.windowKeyChanged(isKey: true)))

        #expect(store.machinesPane.machines.map(\.dot) == [.connected])

        store.send(.remotes(.changed(.change(M.work.id, MachineChange(isEnabled: false)))))

        #expect(remotes.edits == [.change(M.work.id, MachineChange(isEnabled: false))])
        #expect(store.machinesPane.machines.map(\.dot) == [.off])
        #expect(store.state.remotes.offered.isEmpty)

        store.send(.remotes(.changed(.change(M.work.id, MachineChange(isEnabled: true)))))

        #expect(remotes.edits.last == .change(M.work.id, MachineChange(isEnabled: true)))
        #expect(store.machinesPane.machines.map(\.machine.isEnabled) == [true])

        remotes.editError = .cannotEdit
        store.send(.remotes(.changed(.change(M.work.id, MachineChange(isEnabled: false)))))

        #expect(store.machinesPane.machines.map(\.machine.isEnabled) == [true])
        #expect(store.settingsFailure == RemoteMachinesError.cannotEdit.message)
        #expect(store.remotesWriteFailure == nil)
    }

    @Test func aChangeThatIsNotMadeIsSaidAndLeavesTheMachine() async throws {
        await appearWithTwoReady()

        remotes.editError = .cannotEdit
        store.send(.machine(.machine(M.work.id), .disable))

        #expect(store.remotesWriteFailure == RemoteMachinesError.cannotEdit.message)
        #expect(made.agents.allSatisfy { $0.isConnected })
        #expect(store.state.remotes.offered.count == 2)

        store.remotesWriteFailure = nil

        #expect(store.state.remotes.writeFailure == nil)
    }

    /// It was taken out in an editor, and the window did not know.
    @Test func aMachineThatIsGoneFromTheFileGoesFromTheWindowToo() async throws {
        await appearWithTwoReady()

        remotes.list.machines.removeFirst()
        store.send(.machine(.machine(M.work.id), .disable))

        #expect(store.remotesWriteFailure?.contains("no machine named “Work” any more") == true)
        #expect(store.state.sidebarSections.map(\.id) == [.thisMac, .machine("Other")])
    }

    @Test func machinesPutInAnotherOrderStayConnected() async throws {
        await appearWithTwoReady()
        store.send(.remotes(.changed(.move("Other", before: M.work.id))))

        #expect(store.state.sidebarSections.map(\.id) == [.thisMac, .machine("Other"), .machine(M.work.id)])
        #expect(made.agents.count == 2)
        #expect(made.agents.allSatisfy { $0.isConnected })
        #expect(!connections.calls.contains { if case .disconnect = $0 { true } else { false } })
    }

    @Test func quittingEndsTheConnectionOfEveryCatalog() async throws {
        await appearWithTheMacReady()

        store.send(.appWillQuit)

        #expect(made.agents.allSatisfy { !$0.isConnected })
    }

    /// A Mac taken out of the list while its agent is waited for is tried no more.
    @Test func aMacRemovedWhileItIsWaitedForIsNotTriedAgain() async throws {
        await appearWithTheMacReady()

        let first = try #require(made.agents.first)

        first.end(.notReached("Network is unreachable"))
        await waitUntil(timeout: .seconds(30)) {
            if case .reconnecting = store.state.catalog.machines[M.mac]?.phase { true } else { false }
        }

        store.send(.remotes(.loaded(RemoteMachineList(machines: []))))
        timing.elapse(.seconds(1))
        try? await Task.sleep(for: .milliseconds(200))

        #expect(made.agents.count == 1)
        #expect(store.state.catalog.machines[M.mac] == nil)
    }
}
