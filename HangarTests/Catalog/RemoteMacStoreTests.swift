//
//  RemoteMacStoreTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The store with a Mac in the list, whose agent a fake plays: its handler is made on
/// the first effect for it and dropped when its connection ends, a tab of it attaches
/// by its socket, and quitting ends every catalog's connection.
@Suite(.serialized)
@MainActor
struct RemoteMacStoreTests {
    private typealias M = RemoteMacSamples

    private let sessions = FakeTerminalSessions()
    private let remotes = FakeRemoteMachinesLoader()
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
            configLoader: FixedConfigLoader(),
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: remotes,
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in
                let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))

                made.agents.append(agent)

                return agent
            },
            retryTiming: timing,
            searchDelay: nil
        )

        remotes.list = RemoteMachineList(machines: [M.work])
    }

    private func appearWithTheMacReady() async {
        store.send(.windowAppeared)

        await waitUntil(timeout: .seconds(30)) { store.state.catalog.machines[M.mac]?.phase == .ready }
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
