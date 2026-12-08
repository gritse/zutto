//
//  CatalogStoreTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The store with `experimental-relay` on, whose workspaces on this Mac come from a
/// fake agent that keeps the samples' catalog, a workspace "Work" with a tab "build",
/// and answers as an agent does. The sessions are a fake: nothing is attached for real.
@MainActor
struct CatalogStoreTests {
    private let sessions = FakeTerminalSessions()
    private let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
    private let layouts = InMemoryLayoutStore()
    private let store: WorkspacesStore

    private static let workspace = CatalogSamples.workspaceID
    private static let session = CatalogSamples.sessionID

    init() {
        store = WorkspacesStore(
            sessions: sessions,
            configLoader: FixedConfigLoader(config: Config(values: ["experimental-relay": ["true"]])),
            layoutStore: layouts,
            layoutSaves: FakeLayoutSaveSchedule(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: agent,
            catalogTimes: CatalogHandler.Times(pause: .milliseconds(10), tries: 3, reattach: .milliseconds(10)),
            searchDelay: nil
        )

        store.send(.config(.appearanceChanged(isDark: false)))
        store.send(.windowAppeared)
    }

    /// Waits for the agent's snapshot to be in the window.
    private func mirrored() async {
        await waitUntil(timeout: .seconds(30)) { store.state.workspaces.first?.tabs.isEmpty == false }
    }

    private func session(_ id: String) -> SessionID? {
        UUID(uuidString: id).map { SessionID(build: .ofThisApp, uuid: $0) }
    }

    @Test func thisMacsWorkspacesComeFromTheAgentAndTheShownTabIsAttached() async {
        await mirrored()

        let workspace = store.state.workspaces[0]

        #expect(workspace.catalog == CatalogRef(workspace: Self.workspace))
        #expect(workspace.name == "Work")
        #expect(workspace.tabs.map(\.name) == ["build"])
        #expect(store.state.selection == workspace.id)
        #expect(sessions.calls.contains(.attach(tabID(1, 1), session: session(Self.session)!, directory: "/Users/me/work", on: .thisMac)))
        #expect(!sessions.calls.contains { if case .start = $0 { true } else { false } })
    }

    @Test func aTabAnotherHangarMadeAppearsAndIsNotAttachedUntilShown() async {
        await mirrored()

        let other = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7090"
        var catalog = agent.catalog ?? CatalogSamples.catalog(revision: 3)
        let applied = catalog.apply(.create(id: 9, session: other, in: Self.workspace, name: "other"), socketFolder: "/tmp")

        agent.catalog = catalog
        applied.events.forEach(agent.tell)

        await waitUntil(timeout: .seconds(30)) { store.state.workspaces[0].tabs.count == 2 }

        let added = store.state.workspaces[0].tabs[1]

        #expect(added.name == "other")
        #expect(added.relay?.phase == .unattached)

        store.send(.tabs(.tab(added.id, .select), in: 1))

        #expect(sessions.calls.last == .attach(added.id, session: session(other)!, directory: nil, on: .thisMac))
    }

    @Test func aNewTabIsShownAtOnceAndAttachedOnceTheAgentAnswers() async {
        await mirrored()

        store.send(.tabs(.newTabDirectoryChecked("/tmp"), in: 1))

        let added = store.state.workspaces[0].tabs[1]

        #expect(store.state.workspaces[0].selectedTab == added.id)
        #expect(agent.sent.last?.ask == CatalogRequest.createWord)
        #expect(agent.sent.last?.directory == "/tmp")

        await waitUntil(timeout: .seconds(30)) { sessions.calls.last == .attach(added.id, session: added.relay!.session!, directory: "/tmp", on: .thisMac) }

        #expect(agent.catalog?.sessions.count == 2)
    }

    @Test func aNewWorkspaceIsAskedOfTheAgentWithItsTab() async {
        await mirrored()

        store.send(.addWorkspace)

        #expect(store.state.workspaces.count == 2)
        #expect(store.state.selection == store.state.workspaces[1].id)

        await waitUntil(timeout: .seconds(30)) { agent.catalog?.sessions.count == 2 }

        #expect(agent.catalog?.workspaces.count == 2)
        #expect(store.state.workspaces[1].tabs.count == 1)
    }

    @Test func aTabWhoseShellEndedIsClosedByTheAgent() async {
        await mirrored()

        store.send(.tabs(.terminal(tabID(1, 1), .exited(code: 0, ranFor: .seconds(10))), in: 1))

        #expect(store.state.workspaces[0].tabs.isEmpty)
        #expect(sessions.calls.last == .letGo(tabID(1, 1)))

        await waitUntil(timeout: .seconds(30)) { agent.catalog?.sessions.isEmpty == true }
    }

    @Test func closingAWorkspaceAsksTheAgentToCloseIt() async {
        await mirrored()

        store.send(.addWorkspace)
        await waitUntil(timeout: .seconds(30)) { agent.catalog?.workspaces.count == 2 }

        store.send(.workspace(1, .closeRequested))

        await waitUntil(timeout: .seconds(30)) { agent.catalog?.workspaces.count == 1 }

        #expect(store.state.workspaces.map(\.id) == [2])
    }

    @Test func theLayoutKeepsNoWorkspaceOfTheCatalog() async {
        await mirrored()

        #expect(store.state.layout.workspaces.isEmpty)
    }

    @Test func anAgentThatEndsTheConnectionIsSubscribedToAgainAndTheMirrorStays() async {
        await mirrored()

        agent.end()

        await waitUntil(timeout: .seconds(30)) { agent.connects == 2 && agent.sent.last?.ask == CatalogRequest.subscribeWord }

        #expect(agent.sent.last?.since == 3)
        #expect(store.state.workspaces[0].tabs.count == 1)
    }

    @Test func anAgentNotReachedIsANoteWithRetry() async {
        let failing = FakeAgentChannel(connections: [.notReached(reason: "no socket")])
        let store = WorkspacesStore(
            sessions: FakeTerminalSessions(),
            configLoader: FixedConfigLoader(config: Config(values: ["experimental-relay": ["true"]])),
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: failing,
            catalogTimes: CatalogHandler.Times(pause: .milliseconds(10), tries: 2, reattach: .milliseconds(10)),
            searchDelay: nil
        )

        store.send(.config(.appearanceChanged(isDark: false)))
        store.send(.windowAppeared)

        #expect(store.catalogNote == .connecting)

        await waitUntil(timeout: .seconds(30)) { store.catalogNote?.offersRetry == true }

        #expect(store.state.workspaces.isEmpty)

        failing.connections = [nil]
        failing.catalog = CatalogSamples.catalog(revision: 3)
        store.send(.catalog(.retry(.thisMac)))

        await waitUntil(timeout: .seconds(30)) { !store.state.workspaces.isEmpty }

        #expect(store.catalogNote == nil)
    }

    @Test func theOldViewHasNoCatalog() {
        let agent = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: 3))
        let store = WorkspacesStore(
            sessions: FakeTerminalSessions(),
            configLoader: FixedConfigLoader(),
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: agent,
            searchDelay: nil
        )

        store.send(.config(.appearanceChanged(isDark: false)))
        store.send(.windowAppeared)

        #expect(store.state.catalog == CatalogState())
        #expect(agent.connects == 0)
        #expect(store.state.workspaces.count == 1)
        #expect(store.state.workspaces[0].catalog == nil)
        #expect(store.catalogNote == nil)
    }
}
