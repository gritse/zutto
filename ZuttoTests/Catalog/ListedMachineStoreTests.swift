//
//  ListedMachineStoreTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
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
