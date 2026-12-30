//
//  WorkspacesRemoteStoreTests.swift
//  ZuttoTests
//

import Foundation
import SidebarOutline
import Testing
@testable import Zutto
@testable import ZuttoRelay

/// The store with machines in the list, where each machine is a catalog of its own
/// (`ListedMachineStoreTests` has those): what the sidebar shows without one, and what
/// quitting ends. The sessions are a fake, so nothing connects anywhere.
///
/// The tests run one after the other, so that they do not all ask for the main actor
/// at once, where other suites count on a moment's wait.
@Suite(.serialized)
@MainActor
struct WorkspacesRemoteStoreTests {
    private static let playground = RemoteMachine.sample(name: "Playground")

    private let sessions = FakeTerminalSessions()
    private let remotes = FakeRemoteMachinesLoader()
    private let connections = FakeRemoteConnections()
    private let layouts = InMemoryLayoutStore()
    private let store: WorkspacesStore

    init() {
        store = WorkspacesStore(
            sessions: sessions,
            configLoader: FixedConfigLoader(config: .inAppView),
            layoutStore: layouts,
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
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            searchDelay: nil
        )

        remotes.list = RemoteMachineList(machines: [Self.playground])
    }

    /// Whoever lists no machine has a sidebar that does not group, with one group
    /// that holds every workspace, and nothing to be told.
    @Test func storeWithoutMachinesShowsAPlainSidebar() {
        remotes.list = RemoteMachineList()
        store.appear()

        #expect(!store.state.isSidebarGrouped)
        #expect(store.machinesOffered.isEmpty)
        #expect(store.sidebarNodes.map(\.item.id) == store.workspaces.map { .workspace($0.id) })
        #expect(store.remotesNotice == nil)
    }

    /// Log In… enters the machine's line to log in with in the shell of a new tab on
    /// this Mac, which is where `ssh` asks the person: the line is the shared
    /// connection's, and the tab is in a workspace of its own, on this Mac.
    @Test func loggingInEntersTheMachinesLoginLineInANewTabOnThisMac() throws {
        store.appear()

        let before = sessions.calls.count

        store.send(.machine(.machine("Playground"), .logIn))

        let workspace = try #require(store.state.workspaces.last)
        let tab = try #require(workspace.selectedTab)
        let calls = Array(sessions.calls.dropFirst(before))

        #expect(workspace.machine == nil)
        #expect(store.state.selection == workspace.id)
        #expect(calls.contains(.start(tab, shell: .direct, directory: nil)))
        #expect(calls.last == .enter(tab, command: "ssh -- 'Playground'"))
        #expect(connections.calls.contains(.loginCommand(Self.playground)))
    }

    /// Quitting ends every shared connection, through the store: the app delegate
    /// does nothing of its own.
    @Test func quittingEndsEveryConnection() {
        store.appear()
        store.send(.appWillQuit)

        #expect(connections.calls.last == .disconnectAll)
        #expect(connections.calls.filter { $0 == .disconnectAll }.count == 1)
    }
}
