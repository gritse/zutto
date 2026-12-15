//
//  WorkspacesRemoteStoreTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay

/// The store with machines in the list: what the sessions are asked when a workspace
/// on a machine is made, comes back at a launch, and when the list is read again. The
/// sessions are a fake, so nothing connects anywhere.
///
/// The tests run one after the other, so that they do not all ask for the main actor
/// at once, where other suites count on a moment's wait.
@Suite(.serialized)
@MainActor
struct WorkspacesRemoteStoreTests {
    private static let playground = RemoteMachine.sample(name: "Playground")
    private static let first = SessionID(build: .debug, uuid: UUID(uuidString: "11111111-2222-3333-4444-555555555555")!)
    private static let second = SessionID(build: .debug, uuid: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!)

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

    /// A layout as a launch left it: a workspace on this Mac, and one on the
    /// playground with two tabs that ran in sessions there.
    private func saveLayoutWithAWorkspaceOnThePlayground() {
        let onThePlayground = { (session: SessionID) -> SavedSession in
            var saved = session.saved

            saved.machine = "Playground"

            return saved
        }

        layouts.layout = SavedLayout(
            version: 2,
            workspaces: [
                SavedWorkspace(id: 1, tabs: [SavedTab(number: 1)], selectedTab: 1, createdTabCount: 1),
                SavedWorkspace(
                    id: 2,
                    machine: "Playground",
                    tabs: [
                        SavedTab(number: 1, session: onThePlayground(Self.first)),
                        SavedTab(number: 2, session: onThePlayground(Self.second)),
                    ],
                    selectedTab: 1,
                    createdTabCount: 2
                ),
            ],
            selection: 2,
            createdCount: 2
        )
    }

    private func calls(since count: Int) -> [FakeTerminalSessions.Call] {
        Array(sessions.calls.dropFirst(count))
    }

    // MARK: At a launch

    /// The machines are known by the time the layout is brought back: each tab is
    /// connected once, to its session, on its machine, and none without one. Nothing
    /// is started on this Mac for a tab that belongs on a machine.
    @Test func tabsOnAMachineFindTheirSessionsThereOnceWhenTheWindowAppears() {
        saveLayoutWithAWorkspaceOnThePlayground()

        store.appear()

        #expect(sessions.calls == [
            .apply(.inAppView),
            .start(tabID(1, 1), shell: .direct, directory: nil),
            .rejoin(tabID(2, 1), session: Self.first, on: .machine(Self.playground)),
            .rejoin(tabID(2, 2), session: Self.second, on: .machine(Self.playground)),
        ])
        #expect(store.state.selection == 2)
        #expect(store.state.host(ofWorkspace: 2) == .machine(Self.playground))
    }

    /// The window that appears starts nothing on a machine by itself: with no
    /// layout, its first workspace is on this Mac, whatever the list has.
    @Test func windowThatAppearsWithoutALayoutStartsNothingOnAMachine() {
        store.appear()

        #expect(sessions.calls == [.apply(.inAppView), .start(tabID(1, 1), shell: .direct, directory: nil)])
        #expect(store.state.workspaces.map(\.machine) == [nil])
    }

    /// The list cannot be read at launch: the workspace on the machine comes back
    /// and waits. Nothing is started for it, on the machine or on this Mac.
    @Test func workspaceOnAMachineWaitsWhenTheListCannotBeRead() {
        saveLayoutWithAWorkspaceOnThePlayground()
        remotes.error = .unreadable(reason: "not JSON")

        store.appear()

        #expect(sessions.calls == [.apply(.inAppView), .start(tabID(1, 1), shell: .direct, directory: nil)])
        #expect(store.state.host(ofWorkspace: 2) == .unavailable("Playground", .notListed))
        #expect(store.state.workspaces[1].tabs.map(\.relay?.phase) == [.rejoining, .rejoining])

        // The file is mended and read again: the tabs are connected, each once.
        let before = sessions.calls.count

        remotes.error = nil
        store.send(.config(.reloadRequested))

        #expect(calls(since: before).filter { $0 != .apply(.inAppView) } == [
            .rejoin(tabID(2, 1), session: Self.first, on: .machine(Self.playground)),
            .rejoin(tabID(2, 2), session: Self.second, on: .machine(Self.playground)),
        ])
    }

    // MARK: Making a workspace

    @Test func workspaceOnAMachineAsksForASessionThere() {
        store.appear()

        let before = sessions.calls.count

        store.send(.machine(.machine("Playground"), .newWorkspace))

        #expect(calls(since: before) == [.start(tabID(2, 1), shell: .relayed, directory: nil, on: .machine(Self.playground))])
        #expect(store.state.workspaces.map(\.machine) == [nil, "Playground"])
    }

    // MARK: Reading the list again

    private func openAWorkspaceOnThePlayground() -> Int {
        store.appear()
        store.send(.machine(.machine("Playground"), .newWorkspace))
        sessions.onEvent(tabID(2, 1), .sessionStarted(Self.first))

        return sessions.calls.count
    }

    /// A list that says the same as before touches no connection.
    @Test func readingTheSameListAgainAsksNothingOfTheSessions() {
        let before = openAWorkspaceOnThePlayground()

        store.send(.config(.reloadRequested))

        #expect(calls(since: before).filter { $0 != .apply(.inAppView) }.isEmpty)
        #expect(connections.calls.isEmpty)
    }

    /// The machine is switched off: its tabs let go, its connection is ended at
    /// once, and nothing is ended on the machine.
    @Test func switchingAMachineOffLetsGoOfItsTabsAndEndsItsConnection() {
        let before = openAWorkspaceOnThePlayground()

        remotes.list = RemoteMachineList(machines: [.sample(name: "Playground", isEnabled: false)])
        store.send(.config(.reloadRequested))

        #expect(calls(since: before).filter { $0 != .apply(.inAppView) } == [.letGo(tabID(2, 1))])
        #expect(connections.calls == [.disconnect(Self.playground)])
        #expect(store.state.selection == 1)
        #expect(store.state.shownWorkspaces.map(\.id) == [1])

        // Switched on again, the tab finds the session it had.
        let later = sessions.calls.count

        remotes.list = RemoteMachineList(machines: [Self.playground])
        store.send(.config(.reloadRequested))

        #expect(calls(since: later).filter { $0 != .apply(.inAppView) } == [.rejoin(tabID(2, 1), session: Self.first, on: .machine(Self.playground))])
        #expect(connections.calls == [.disconnect(Self.playground)])
        #expect(store.state.shownWorkspaces.map(\.id) == [1, 2])
    }

    /// The machine is reached elsewhere: the tab lets go, the connection to where
    /// the machine was is ended, and the tab finds its session where it is now.
    @Test func changingAMachinesDestinationMovesItsTabsToTheNewOne() {
        let before = openAWorkspaceOnThePlayground()
        let moved = RemoteMachine.sample(name: "Playground", destination: "claude@192.168.34.6")

        remotes.list = RemoteMachineList(machines: [moved])
        store.send(.config(.reloadRequested))

        #expect(calls(since: before).filter { $0 != .apply(.inAppView) } == [
            .letGo(tabID(2, 1)),
            .rejoin(tabID(2, 1), session: Self.first, on: .machine(moved)),
        ])

        // The connection to where the machine was, and not the one to where it is.
        #expect(connections.calls == [.disconnect(Self.playground)])
    }

    /// A list that cannot be read again keeps the machines, and every connection.
    @Test func listThatCannotBeReadAgainLeavesTheTabsConnected() {
        let before = openAWorkspaceOnThePlayground()

        remotes.error = .unreadable(reason: "not JSON")
        store.send(.config(.reloadRequested))

        #expect(calls(since: before).filter { $0 != .apply(.inAppView) }.isEmpty)
        #expect(connections.calls.isEmpty)
        #expect(store.state.host(ofWorkspace: 2) == .machine(Self.playground))
    }

    // MARK: Closing and quitting

    /// A tab on a machine that still finds its session is closed: the machine is
    /// asked to end the session, since the tab may have no connection to say it on.
    @Test func closingATabThatIsFindingItsSessionAsksItsMachineToEndIt() {
        saveLayoutWithAWorkspaceOnThePlayground()
        store.appear()

        let before = sessions.calls.count

        store.send(.tabs(.tab(tabID(2, 1), .closeRequested), in: 2))

        #expect(calls(since: before) == [.end(tabID(2, 1)), .endNow(tabID(2, 1), session: Self.first, on: .machine(Self.playground))])
        #expect(store.state.workspaces[1].tabs.map(\.id) == [tabID(2, 2)])
    }

    /// The layout of a window with a workspace on a machine is saved as version 2,
    /// with the machine's name.
    @Test func layoutWithAWorkspaceOnAMachineIsSavedAsVersionTwo() {
        _ = openAWorkspaceOnThePlayground()

        store.send(.layout(.saveDue))

        #expect(layouts.layout?.version == 2)
        #expect(layouts.layout?.workspaces.map(\.machine) == [nil, "Playground"])
        #expect(layouts.layout?.workspaces[1].tabs[0].session?.machine == "Playground")
    }

    /// A tab that lost its connection is tried again: what is left of the try
    /// before is let go of, and its session is asked for on its machine.
    @Test func reconnectingATabAsksForItsSessionAgain() {
        let before = openAWorkspaceOnThePlayground()

        sessions.onEvent(tabID(2, 1), .sessionLost(.connectionLost))
        store.send(.tabs(.tab(tabID(2, 1), .reconnect), in: 2))

        #expect(calls(since: before) == [.letGo(tabID(2, 1)), .rejoin(tabID(2, 1), session: Self.first, on: .machine(Self.playground))])
        #expect(store.state.workspaces[1].tabs[0].relay?.phase == .rejoining)
    }

    // MARK: What the views read

    /// The parts of the state the sidebar and the menus read, each as the state has it.
    @Test func sidebarAndMenusReadTheMachinesFromTheStore() {
        remotes.list = RemoteMachineList(machines: [Self.playground], problems: [.duplicateName("Playground")])

        _ = openAWorkspaceOnThePlayground()

        #expect(store.isSidebarGrouped)
        #expect(store.machinesOffered == [Self.playground])
        #expect(store.sidebarSections.map(\.id) == [.thisMac, .machine("Playground")])
        #expect(store.sidebarSections == store.state.sidebarSections)
        #expect(store.remotesNotice == RemotesNotice(ignored: ["a second machine named \"Playground\""]))
        #expect(store.selectedWorkspaceNote == nil)
        #expect(store.tabDropTargets.isEmpty)
    }

    /// Whoever lists no machine has a sidebar that does not group, with one group
    /// that holds every workspace, and nothing to be told.
    @Test func storeWithoutMachinesShowsAPlainSidebar() {
        remotes.list = RemoteMachineList()
        store.appear()

        #expect(!store.isSidebarGrouped)
        #expect(store.machinesOffered.isEmpty)
        #expect(store.sidebarSections.map(\.workspaces) == [store.workspaces])
        #expect(store.remotesNotice == nil)
    }

    /// A drag that ends in a machine's group moves a workspace among that machine's.
    @Test func movingAWorkspaceWithinItsMachinesGroupReordersIt() {
        _ = openAWorkspaceOnThePlayground()
        store.send(.machine(.machine("Playground"), .newWorkspace))

        store.send(.moveWorkspaces([3], before: 2, in: .machine("Playground")))

        #expect(store.sidebarSections.map { $0.workspaces.map(\.id) } == [[1], [3, 2]])

        store.send(.moveWorkspaces([3], before: 1, in: .thisMac))

        #expect(store.sidebarSections.map { $0.workspaces.map(\.id) } == [[1], [3, 2]])
    }

    // MARK: The header's Reconnect and Log In

    @Test func reconnectingAMachineAsksForTheSessionsOfItsLostTabsAgain() {
        let before = openAWorkspaceOnThePlayground()

        sessions.onEvent(tabID(2, 1), .sessionLost(.couldNotReach(.hostNotReached(reason: "ssh: no route to host"))))
        store.send(.machine(.machine("Playground"), .reconnect))

        #expect(calls(since: before) == [.letGo(tabID(2, 1)), .rejoin(tabID(2, 1), session: Self.first, on: .machine(Self.playground))])
    }

    /// The machine's login line is entered in the shell of a new tab on this Mac,
    /// which is where ssh asks the person.
    @Test func loggingInEntersTheMachinesLoginLineInANewTabOnThisMac() {
        let before = openAWorkspaceOnThePlayground()

        store.send(.machine(.machine("Playground"), .logIn))

        #expect(calls(since: before) == [
            .start(tabID(3, 1), shell: .direct, directory: nil),
            .enter(tabID(3, 1), command: "ssh -- 'Playground'"),
        ])
        #expect(connections.calls == [.loginCommand(Self.playground)])
        #expect(store.state.workspaces.map(\.machine) == [nil, "Playground", nil])
        #expect(store.state.selection == 3)
    }

    /// Quitting ends every shared connection, through the store: the app delegate
    /// does nothing of its own.
    @Test func quittingEndsEveryConnection() {
        store.appear()
        store.send(.appWillQuit)

        #expect(connections.calls.last == .disconnectAll)
        #expect(connections.calls.filter { $0 == .disconnectAll }.count == 1)
    }

    @Test func menuShowsTheRemoteCommandOnceAWorkspaceIsOnAMachine() {
        store.appear()

        #expect(!store.showsRemoteCommands)

        store.send(.machine(.machine("Playground"), .newWorkspace))

        #expect(store.showsRemoteCommands)
        #expect(!store.enabledCommands.contains(.reconnectTab))

        sessions.onEvent(tabID(2, 1), .sessionStarted(Self.first))
        sessions.onEvent(tabID(2, 1), .sessionLost(.connectionLost))

        #expect(store.enabledCommands.contains(.reconnectTab))

        store.perform(.reconnectTab)

        #expect(store.state.workspaces[1].tabs[0].relay?.phase == .rejoining)
    }
}
