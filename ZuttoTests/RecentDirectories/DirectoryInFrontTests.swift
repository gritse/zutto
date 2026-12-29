//
//  DirectoryInFrontTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Which directory is in front of the person, and that the time in it counts whatever
/// brought it there or took it away.
struct DirectoryInFrontTests {
    private typealias M = ListedMachineSamples
    private typealias S = CatalogWindowSamples

    /// The directory of the samples' tab "build".
    private static let work = RecentDirectory(path: "/Users/me/work")
    private static let infra = RecentDirectory(path: "/Users/me/infra")

    private static let count = WorkspacesEffect.recentDirectories(.count(work))
    private static let stop = WorkspacesEffect.recentDirectories(.stopCounting)

    /// What an action asks of the recent directories.
    private static func recents(_ action: WorkspacesAction, on state: inout WorkspacesState) -> [WorkspacesEffect] {
        workspacesReduce(state: &state, action: action).filter { effect in
            if case .recentDirectories = effect { true } else { false }
        }
    }

    private static func attach(_ tab: WorkspaceTab.ID, in state: inout WorkspacesState) {
        workspacesReduce(state: &state, action: .tabs(.terminal(tab, .attached(title: nil, status: nil)), in: tab.workspace))
    }

    /// A window with the samples' catalog, its first tab attached and its recent
    /// directories read: the time in "work" counts.
    private static func window(_ catalog: Catalog = CatalogSamples.catalog(revision: 3)) -> WorkspacesState {
        var state = S.mirrored(catalog)

        attach(tabID(1, 1), in: &state)
        workspacesReduce(state: &state, action: .recentDirectories(.loaded([], home: "/Users/me")))

        return state
    }

    /// Tells where the shell of a tab is.
    private static func facts(_ session: String, in directory: String, on machine: CatalogMachine = .thisMac) -> WorkspacesAction {
        .catalog(.told(machine, .facts([session: CatalogFacts(directory: directory)])))
    }

    @Test func theTimeCountsOnceTheFileWasRead() {
        var state = S.mirrored()

        Self.attach(tabID(1, 1), in: &state)

        #expect(state.directoryInFront == Self.work)
        #expect(!state.recentDirectories.isCounting)
        #expect(Self.recents(.recentDirectories(.loaded([], home: "/Users/me")), on: &state) == [Self.count])
    }

    @Test func aShellThatGoesElsewhereCountsThere() {
        var state = Self.window()

        #expect(Self.recents(Self.facts(CatalogSamples.sessionID, in: Self.infra.path), on: &state) == [.recentDirectories(.count(Self.infra))])
    }

    @Test func aShellOfATabInTheBackCountsNowhere() {
        var state = Self.window(S.twoWorkspaces())

        #expect(Self.recents(Self.facts(S.testID, in: Self.infra.path), on: &state).isEmpty)
        #expect(state.directoryInFront == Self.work)
    }

    @Test func anotherTabOrWorkspaceIsAnotherDirectory() {
        var state = Self.window(S.twoWorkspaces())

        Self.attach(tabID(1, 2), in: &state)
        workspacesReduce(state: &state, action: Self.facts(S.testID, in: Self.infra.path))

        #expect(Self.recents(.tabs(.goToTab(2), in: 1), on: &state) == [.recentDirectories(.count(Self.infra))])

        // The tab there is not attached yet.
        #expect(Self.recents(.selectWorkspace(2), on: &state) == [Self.stop])
    }

    @Test func aTabInTheSameDirectoryGoesOnCounting() {
        var state = Self.window(S.twoWorkspaces())

        Self.attach(tabID(1, 2), in: &state)

        #expect(Self.recents(.tabs(.goToTab(2), in: 1), on: &state).isEmpty)
        #expect(state.recentDirectories.isCounting)
    }

    @Test func theFocusedPaneOfASplitIsTheOneInFront() {
        var state = Self.window(S.sessions(2, splits: [[1, 2]]))

        Self.attach(tabID(1, 2), in: &state)
        workspacesReduce(state: &state, action: Self.facts(S.sessionID(1), in: Self.work.path))
        workspacesReduce(state: &state, action: Self.facts(S.sessionID(2), in: Self.infra.path))
        #expect(state.directoryInFront == Self.work)

        #expect(Self.recents(.tabs(.selectPane(.next), in: 1), on: &state) == [.recentDirectories(.count(Self.infra))])
    }

    @Test func nothingCountsWhileTheKeyboardIsElsewhere() {
        for (leave, back) in [
            (WorkspacesAction.windowKeyChanged(isKey: false), WorkspacesAction.windowKeyChanged(isKey: true)),
            (.windowActivityChanged(isActive: false), .windowActivityChanged(isActive: true)),
        ] {
            var state = Self.window()

            #expect(Self.recents(leave, on: &state) == [Self.stop])
            #expect(Self.recents(back, on: &state) == [Self.count])
        }
    }

    @Test func aTabAnotherZuttoTookDoesNotCount() {
        var state = Self.window()

        state.workspaces[0].tabs[0].relay?.phase = .detached

        #expect(state.directoryInFront == nil)
    }

    @Test func aTabWhoseAgentIsNotReachedDoesNotCount() {
        var state = Self.window()

        state.catalog.machines[.thisMac]?.phase = .connecting

        #expect(state.directoryInFront == nil)
    }

    @Test func aTabOfAMachineIsInADirectoryThere() {
        var state = M.both()

        Self.attach(tabID(2, 1), in: &state)
        workspacesReduce(state: &state, action: .selectWorkspace(2))

        #expect(state.directoryInFront == RecentDirectory(machine: "Work", path: Self.work.path))
    }

    @Test func aTabOfTheOldViewCountsToo() {
        var state = WorkspacesState(workspaces: [.sample(id: 1, tabs: [1], selected: 1)], selection: 1)

        #expect(state.directoryInFront == nil)

        state.workspaces[0].tabs[0].directory = Self.infra.path

        #expect(state.directoryInFront == Self.infra)
    }
}
