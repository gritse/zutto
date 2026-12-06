//
//  WorkspacesMovingTabsTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// Tabs dropped on another workspace's row in the sidebar move there, with their shells
/// running.
struct WorkspacesMovingTabsTests {
    /// Workspace 1, which the window shows, with tabs 1, 2 and 3 and tab 2 selected, and
    /// workspace 2 with tabs 1 and 2 and tab 1 selected.
    private func makeState() -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 1)

        state.workspaces[0] = .sample(id: 1, tabs: [1, 2, 3], selected: 2)
        state.workspaces[1] = .sample(id: 2, tabs: [1, 2], selected: 1)

        return state
    }

    private static let session = ClaudeSession(id: "b7300cd9-e472-49ee-bd42-1f06a7111317")

    /// What dropping tab 3 of workspace 1 on workspace 2 does to the state of
    /// `makeState()`: the tab, as it is, goes to the end of workspace 2 under number 3.
    private func moveTab3(in state: inout WorkspacesState) {
        let tab = state.workspaces[0].tabs.removeLast()

        state.workspaces[1].tabs.append(tab.moved(to: tabID(2, 3)))
        state.workspaces[1].createdTabCount = 3
    }

    // MARK: Drop targets

    @Test func tabsCanBeDroppedOnEveryWorkspaceButTheSelectedOne() {
        #expect(WorkspacesState.sample(ids: [1, 2, 3], selection: 2).tabDropTargets == [1, 3])
        #expect(WorkspacesState.sample(ids: [1], selection: 1).tabDropTargets.isEmpty)
        #expect(WorkspacesState.sample(ids: [1, 2], selection: nil).tabDropTargets == [1, 2])
    }

    // MARK: Moving

    /// The target keeps its selected tab, and the window the workspace it shows.
    @Test func droppedTabMovesToTheEndOfTheWorkspaceUnderItsNextNumber() {
        var state = makeState()

        expect(
            .workspace(2, .tabsDropped([tabID(1, 3)])),
            on: &state,
            effects: [.tabs(.moveSession(tabID(1, 3), to: tabID(2, 3)))]
        ) { state in
            state.workspaces[0].tabs.removeLast()
            state.workspaces[1].tabs.append(WorkspaceTab(id: tabID(2, 3)))
            state.workspaces[1].createdTabCount = 3
        }
    }

    @Test func movedTabKeepsItsNameDirectoryStatusAndClaudeSession() {
        var state = makeState()

        state.workspaces[0].tabs[2].name = "Deploy"
        state.workspaces[0].tabs[2].title = "vim"
        state.workspaces[0].tabs[2].directory = "/tmp/project"
        state.workspaces[0].tabs[2].status = .claudeCode(.working)
        state.workspaces[0].tabs[2].claudeSession = Self.session

        let tab = state.workspaces[0].tabs[2]

        expect(
            .workspace(2, .tabsDropped([tabID(1, 3)])),
            on: &state,
            effects: [
                .tabs(.moveSession(tabID(1, 3), to: tabID(2, 3))),
                .tabs(.findClaudeSession(tabID(2, 3), known: Self.session)),
            ]
        ) { state in
            state.workspaces[0].tabs.removeLast()
            state.workspaces[1].tabs.append(tab.moved(to: tabID(2, 3)))
            state.workspaces[1].createdTabCount = 3
        }

        #expect(state.workspaces[1].tabs[2].name == "Deploy")
        #expect(state.workspaces[1].tabs[2].directory == "/tmp/project")
    }

    @Test func movingTheSelectedTabSelectsTheTabThatTakesItsPlace() {
        var state = makeState()

        expect(
            .workspace(2, .tabsDropped([tabID(1, 2)])),
            on: &state,
            effects: [.tabs(.moveSession(tabID(1, 2), to: tabID(2, 3)))]
        ) { state in
            state.workspaces[0].tabs.remove(at: 1)
            state.workspaces[0].selectedTab = tabID(1, 3)
            state.workspaces[1].tabs.append(WorkspaceTab(id: tabID(2, 3)))
            state.workspaces[1].createdTabCount = 3
        }
    }

    @Test func movingTheSelectedTabAtTheEndOfTheStripSelectsTheTabBeforeIt() {
        var state = makeState()

        state.workspaces[0].selectedTab = tabID(1, 3)

        expect(
            .workspace(2, .tabsDropped([tabID(1, 3)])),
            on: &state,
            effects: [.tabs(.moveSession(tabID(1, 3), to: tabID(2, 3)))]
        ) { state in
            moveTab3(in: &state)
            state.workspaces[0].selectedTab = tabID(1, 2)
        }
    }

    @Test func movingATabThatIsNotSelectedKeepsTheSourceSelection() {
        var state = makeState()

        expect(
            .workspace(2, .tabsDropped([tabID(1, 1)])),
            on: &state,
            effects: [.tabs(.moveSession(tabID(1, 1), to: tabID(2, 3)))]
        ) { state in
            state.workspaces[0].tabs.removeFirst()
            state.workspaces[1].tabs.append(WorkspaceTab(id: tabID(2, 3)))
            state.workspaces[1].createdTabCount = 3
        }
    }

    /// The reducer does not keep tabs off the workspace the window shows; the sidebar
    /// does, as its tab strip shows only that workspace's tabs.
    @Test func tabOfAnotherWorkspaceDroppedOnTheShownOneMovesIn() {
        var state = makeState()

        expect(
            .workspace(1, .tabsDropped([tabID(2, 1)])),
            on: &state,
            effects: [.tabs(.moveSession(tabID(2, 1), to: tabID(1, 4)))]
        ) { state in
            state.workspaces[1].tabs.removeFirst()
            state.workspaces[1].selectedTab = tabID(2, 2)
            state.workspaces[0].tabs.append(WorkspaceTab(id: tabID(1, 4)))
            state.workspaces[0].createdTabCount = 4
        }
    }

    @Test func tabsOfTheTargetAmongTheDroppedOnesStayWhereTheyAre() {
        var state = makeState()

        expect(
            .workspace(2, .tabsDropped([tabID(2, 1), tabID(1, 3)])),
            on: &state,
            effects: [.tabs(.moveSession(tabID(1, 3), to: tabID(2, 3)))]
        ) { state in
            moveTab3(in: &state)
        }
    }

    @Test func workspaceWithoutTabsSelectsTheTabThatMovesIn() {
        var state = makeState()

        state.workspaces[1] = .sample(id: 2)

        expect(
            .workspace(2, .tabsDropped([tabID(1, 3), tabID(1, 1)])),
            on: &state,
            effects: [
                .tabs(.moveSession(tabID(1, 1), to: tabID(2, 1))),
                .tabs(.moveSession(tabID(1, 3), to: tabID(2, 2))),
            ]
        ) { state in
            state.workspaces[0].tabs = [WorkspaceTab(id: tabID(1, 2))]
            state.workspaces[1].tabs = [WorkspaceTab(id: tabID(2, 1)), WorkspaceTab(id: tabID(2, 2))]
            state.workspaces[1].selectedTab = tabID(2, 1)
            state.workspaces[1].createdTabCount = 2
        }
    }

    @Test func severalTabsMoveInTheirOrderInTheStrip() {
        var state = makeState()

        state.workspaces.append(.sample(id: 3, tabs: [2, 1], selected: 1))
        state.createdCount = 3

        expect(
            .workspace(2, .tabsDropped([tabID(3, 1), tabID(1, 3), tabID(3, 2), tabID(1, 1)])),
            on: &state,
            effects: [
                .tabs(.moveSession(tabID(1, 1), to: tabID(2, 3))),
                .tabs(.moveSession(tabID(1, 3), to: tabID(2, 4))),
                .tabs(.moveSession(tabID(3, 2), to: tabID(2, 5))),
                .tabs(.moveSession(tabID(3, 1), to: tabID(2, 6))),
            ]
        ) { state in
            state.workspaces[0].tabs = [WorkspaceTab(id: tabID(1, 2))]
            state.workspaces[1].tabs += (3...6).map { WorkspaceTab(id: tabID(2, $0)) }
            state.workspaces[1].createdTabCount = 6

            // Workspace 3 lost its last tab, and closes with it.
            state.workspaces.removeLast()
        }
    }

    // MARK: What is left behind

    @Test func movingTheLastTabClosesItsWorkspaceAndEndsNoSession() {
        var state = makeState()

        state.workspaces[0] = .sample(id: 1, tabs: [1], selected: 1)

        expect(
            .workspace(2, .tabsDropped([tabID(1, 1)])),
            on: &state,
            effects: [.tabs(.moveSession(tabID(1, 1), to: tabID(2, 3)))]
        ) { state in
            state.workspaces.removeFirst()
            state.workspaces[0].tabs.append(WorkspaceTab(id: tabID(2, 3)))
            state.workspaces[0].createdTabCount = 3
            state.selection = 2
        }
    }

    /// The window shows what takes the closed workspace's place, as when it is closed,
    /// and not the workspace the tab went to.
    @Test func movingTheLastTabOfTheShownWorkspaceShowsTheOneThatTakesItsPlace() {
        var state = WorkspacesState.sample(ids: [1, 2, 3], selection: 2)

        state.workspaces = [1, 2, 3].map { Workspace.sample(id: $0, tabs: [1], selected: 1) }

        expect(
            .workspace(1, .tabsDropped([tabID(2, 1)])),
            on: &state,
            effects: [.tabs(.moveSession(tabID(2, 1), to: tabID(1, 2)))]
        ) { state in
            state.workspaces.remove(at: 1)
            state.workspaces[0].tabs.append(WorkspaceTab(id: tabID(1, 2)))
            state.workspaces[0].createdTabCount = 2
            state.selection = 3
        }
    }

    @Test func movingTheLastTabLeavesAnEmptyWorkspaceWhenTheSettingSaysSo() {
        var state = makeState()

        state.config = Config(values: ["workspace-close-on-last-tab": ["false"]])
        state.workspaces[0] = .sample(id: 1, tabs: [1], selected: 1)

        expect(
            .workspace(2, .tabsDropped([tabID(1, 1)])),
            on: &state,
            effects: [.tabs(.moveSession(tabID(1, 1), to: tabID(2, 3)))]
        ) { state in
            state.workspaces[0].tabs = []
            state.workspaces[0].selectedTab = nil
            state.workspaces[1].tabs.append(WorkspaceTab(id: tabID(2, 3)))
            state.workspaces[1].createdTabCount = 3
        }
    }

    @Test func newTabInTheSourceDoesNotTakeTheMovedTabsNumber() {
        var state = makeState()

        workspacesReduce(state: &state, action: .workspace(2, .tabsDropped([tabID(1, 3)])))

        expect(
            .tabs(.newTabDirectoryChecked(nil), in: 1),
            on: &state,
            effects: [.tabs(.startSession(tabID(1, 4), .direct))]
        ) { state in
            state.workspaces[0].tabs.append(WorkspaceTab(id: tabID(1, 4)))
            state.workspaces[0].selectedTab = tabID(1, 4)
            state.workspaces[0].createdTabCount = 4
        }
    }

    // MARK: Nothing to move

    @Test func droppingOnTheWorkspaceTheTabIsInChangesNothing() {
        var state = makeState()

        expect(.workspace(1, .tabsDropped([tabID(1, 3)])), on: &state)
    }

    @Test func droppingOnAWorkspaceThatIsGoneChangesNothing() {
        var state = makeState()

        expect(.workspace(9, .tabsDropped([tabID(1, 3)])), on: &state)
    }

    @Test func droppingATabThatIsGoneChangesNothing() {
        var state = makeState()

        expect(.workspace(2, .tabsDropped([tabID(1, 7), tabID(5, 1)])), on: &state)
    }

    @Test func nothingMovesWhileACloseQuestionIsOpen() {
        var state = makeState()

        state.closing.confirmation = CloseConfirmation(target: .tab(tabID(1, 2)), processNames: ["vim"])

        expect(.workspace(2, .tabsDropped([tabID(1, 3)])), on: &state)
    }

    // MARK: What goes with the tab

    @Test func movedTabWithAFindBarClosesItBeforeMoving() {
        var state = makeState()

        state.workspaces[0].tabs[2].search = TabSearch(text: "error")

        expect(
            .workspace(2, .tabsDropped([tabID(1, 3)])),
            on: &state,
            effects: [
                .tabs(.search(.clear, in: tabID(1, 3))),
                .tabs(.moveSession(tabID(1, 3), to: tabID(2, 3))),
            ]
        ) { state in
            state.workspaces[0].tabs.removeLast()
            state.workspaces[1].tabs.append(WorkspaceTab(id: tabID(2, 3)))
            state.workspaces[1].createdTabCount = 3
        }
    }

    @Test func movedTabRunningClaudeCodeIsAskedForItsSessionUnderItsNewID() {
        var state = makeState()

        state.workspaces[0].tabs[2].status = .claudeCode()

        expect(
            .workspace(2, .tabsDropped([tabID(1, 3)])),
            on: &state,
            effects: [
                .tabs(.moveSession(tabID(1, 3), to: tabID(2, 3))),
                .tabs(.findClaudeSession(tabID(2, 3), known: nil)),
            ],
            changes: moveTab3
        )
    }

    @Test func movedTabRunningClaudeCodeIsNotAskedForItsSessionWhenSessionsAreNotKept() {
        var state = makeState()

        state.config = Config(values: ["tab-restore-claude-code-session": ["false"]])
        state.workspaces[0].tabs[2].status = .claudeCode()

        expect(
            .workspace(2, .tabsDropped([tabID(1, 3)])),
            on: &state,
            effects: [.tabs(.moveSession(tabID(1, 3), to: tabID(2, 3)))],
            changes: moveTab3
        )
    }

    @Test func movedTabThatNeedsInputIsNotHeardAgain() {
        var state = makeState()

        state.workspaces[0].tabs[2].status = .claudeCode(.blocked)

        // No sound: the tab asked before it moved.
        expect(
            .workspace(2, .tabsDropped([tabID(1, 3)])),
            on: &state,
            effects: [
                .tabs(.moveSession(tabID(1, 3), to: tabID(2, 3))),
                .tabs(.findClaudeSession(tabID(2, 3), known: nil)),
            ],
            changes: moveTab3
        )

        #expect(state.workspaces[1].tabs[2].attention == .needsInput)
    }

    @Test func movingATabSchedulesALayoutSave() {
        var state = makeState()

        state.layoutPhase = .loaded

        expect(
            .workspace(2, .tabsDropped([tabID(1, 3)])),
            on: &state,
            effects: [.tabs(.moveSession(tabID(1, 3), to: tabID(2, 3))), .layout(.scheduleSave)],
            changes: moveTab3
        )
    }

    /// What was on its way for the tab before it moved comes back under its old id, and
    /// finds no tab there.
    @Test func lateAnswersForTheOldIDChangeNothing() {
        var state = makeState()

        state.workspaces[0].tabs[2].status = .claudeCode()
        state.workspaces[0].tabs[2].claudeSession = Self.session

        workspacesReduce(state: &state, action: .workspace(2, .tabsDropped([tabID(1, 3)])))
        workspacesReduce(state: &state, action: .tabs(.search(.start, in: tabID(2, 3)), in: 2))

        let old = tabID(1, 3)
        let other = ClaudeSession(id: "c1f0f7a2-1d4e-4c2b-9b8a-2f7e3d5a6b7c")

        expect(.tabs(.terminal(old, .exited(code: 0, ranFor: .seconds(60))), in: 1), on: &state)
        expect(.tabs(.terminal(old, .titleChanged("vim")), in: 1), on: &state)
        expect(.tabs(.claudeSessionFound(old, other), in: 1), on: &state)
        expect(.tabs(.claudeSessionChecked(old, canResume: true), in: 1), on: &state)
        expect(.tabs(.search(.matched(text: "error", SearchMatches(index: 1, total: 2)), in: old), in: 1), on: &state)
    }
}
