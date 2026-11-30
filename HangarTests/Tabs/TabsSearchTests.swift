//
//  TabsSearchTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// How the tabs of a workspace hand a search action on to the search of one tab, and
/// what they add to it.
struct TabsSearchTests {
    /// Workspace 1 with two tabs, the first selected, and a search open in it.
    private func makeWorkspace(searching text: String? = nil) -> Workspace {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        if let text {
            workspace.tabs[0].search = TabSearch(text: text)
        }

        return workspace
    }

    @Test func searchActionChangesTheSearchOfTheTabItNames() {
        var workspace = makeWorkspace()

        expect(.search(.start, in: tabID(2)), on: &workspace) {
            $0.tabs[1].search = TabSearch()
        }
    }

    @Test func whatTheSearchAsksForIsAskedOfThatTabsTerminal() {
        var workspace = makeWorkspace(searching: "")

        expect(
            .search(.textChanged("error"), in: tabID(1)),
            on: &workspace,
            effects: [.search(.find(text: "error", isCaseSensitive: false, .latest), in: tabID(1))]
        ) {
            $0.tabs[0].search?.text = "error"
        }
    }

    @Test func searchActionForAnUnknownTabDoesNothing() {
        var workspace = makeWorkspace()

        expect(.search(.start, in: tabID(9)), on: &workspace)
        expect(.search(.textChanged("error"), in: tabID(9)), on: &workspace)
    }

    @Test func commandThatNamesNoTabActsOnTheSelectedTab() {
        var workspace = makeWorkspace()

        expect(.searchInSelectedTab(.start), on: &workspace) {
            $0.tabs[0].search = TabSearch()
        }

        expect(.searchInSelectedTab(.useSelection), on: &workspace, effects: [.search(.readSelection, in: tabID(1))])
    }

    @Test func commandThatNamesNoTabLeavesTheSearchOfAnotherTabAlone() {
        var workspace = makeWorkspace(searching: "error")

        workspace.selectedTab = tabID(2)

        expect(.searchInSelectedTab(.navigate(.next)), on: &workspace)
        expect(.searchInSelectedTab(.end), on: &workspace)
    }

    @Test func commandWithoutASelectedTabDoesNothing() {
        var workspace = Workspace.sample()

        expect(.searchInSelectedTab(.start), on: &workspace)
        expect(.searchInSelectedTab(.useSelection), on: &workspace)
    }

    @Test func findBarThatClosesGivesTheKeyboardBackToItsTerminal() {
        var workspace = makeWorkspace(searching: "error")

        expect(
            .searchInSelectedTab(.end),
            on: &workspace,
            effects: [.search(.clear, in: tabID(1)), .focusTerminal(tabID(1))]
        ) {
            $0.tabs[0].search = nil
        }
    }

    @Test func endingASearchThatIsNotOpenLeavesTheKeyboardWhereItIs() {
        var workspace = makeWorkspace()

        expect(.searchInSelectedTab(.end), on: &workspace)
    }

    @Test func openSearchIsNotPartOfTheSavedLayout() {
        let plain = WorkspacesState(workspaces: [makeWorkspace()], selection: 1)
        let searching = WorkspacesState(workspaces: [makeWorkspace(searching: "error")], selection: 1)

        #expect(plain.layout == searching.layout)
    }
}
