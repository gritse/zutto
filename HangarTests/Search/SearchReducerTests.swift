//
//  SearchReducerTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// What the find bar of a tab does to the tab, and what it asks of the terminal.
struct SearchReducerTests {
    /// Workspace 1 with two tabs, the first selected, and a search open in it.
    private func makeWorkspace(searching text: String? = nil) -> Workspace {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        if let text {
            workspace.tabs[0].search = TabSearch(text: text)
        }

        return workspace
    }

    // MARK: Opening and closing

    @Test func startingASearchOpensTheFindBarOfTheSelectedTab() {
        var workspace = makeWorkspace()

        expect(.startSearch, on: &workspace) {
            $0.tabs[0].search = TabSearch()
        }
    }

    @Test func startingASearchThatIsOpenAsksForTheKeyboardAgainAndKeepsTheText() {
        var workspace = makeWorkspace(searching: "error")

        expect(.startSearch, on: &workspace) {
            $0.tabs[0].search?.focusRequests = 2
        }
    }

    @Test func startingASearchWithoutASelectedTabDoesNothing() {
        var workspace = Workspace.sample()

        expect(.startSearch, on: &workspace)
    }

    @Test func endingTheSearchClosesTheBarClearsTheMatchAndGivesTheTerminalTheKeyboard() {
        var workspace = makeWorkspace(searching: "error")

        expect(.endSearch, on: &workspace, effects: [.clearSearch(tabID(1)), .focusTerminal(tabID(1))]) {
            $0.tabs[0].search = nil
        }
    }

    @Test func endingASearchThatIsNotOpenDoesNothing() {
        var workspace = makeWorkspace()

        expect(.endSearch, on: &workspace)
    }

    // MARK: Typing

    @Test func typingSearchesForTheNewestMatch() {
        var workspace = makeWorkspace(searching: "")

        expect(
            .searchTextChanged(tabID(1), "error"),
            on: &workspace,
            effects: [.search(tabID(1), text: "error", isCaseSensitive: false, .latest)]
        ) {
            $0.tabs[0].search?.text = "error"
        }
    }

    @Test func typingACapitalLetterMakesTheSearchCaseSensitive() {
        var workspace = makeWorkspace(searching: "err")

        expect(
            .searchTextChanged(tabID(1), "Error"),
            on: &workspace,
            effects: [.search(tabID(1), text: "Error", isCaseSensitive: true, .latest)]
        ) {
            $0.tabs[0].search?.text = "Error"
        }
    }

    @Test func typingForgetsWhereTheLastTextMatched() {
        var workspace = makeWorkspace(searching: "err")

        workspace.tabs[0].search?.matches = SearchMatches(index: 2, total: 14)

        expect(
            .searchTextChanged(tabID(1), "erro"),
            on: &workspace,
            effects: [.search(tabID(1), text: "erro", isCaseSensitive: false, .latest)]
        ) {
            $0.tabs[0].search?.text = "erro"
            $0.tabs[0].search?.matches = nil
        }
    }

    @Test func emptyingTheTextSearchesForNothingAndClearsTheMatch() {
        var workspace = makeWorkspace(searching: "e")

        workspace.tabs[0].search?.matches = SearchMatches(index: 1, total: 3)

        expect(.searchTextChanged(tabID(1), ""), on: &workspace, effects: [.clearSearch(tabID(1))]) {
            $0.tabs[0].search?.text = ""
            $0.tabs[0].search?.matches = nil
        }
    }

    @Test func sameTextAgainSearchesNothing() {
        var workspace = makeWorkspace(searching: "error")

        expect(.searchTextChanged(tabID(1), "error"), on: &workspace)
    }

    @Test func textForATabWithoutAFindBarIsIgnored() {
        var workspace = makeWorkspace()

        expect(.searchTextChanged(tabID(2), "error"), on: &workspace)
        expect(.searchTextChanged(tabID(9), "error"), on: &workspace)
    }

    // MARK: Going through the matches

    @Test(arguments: [SearchDirection.next, .previous])
    func navigatingGoesToTheNextOrThePreviousMatch(direction: SearchDirection) {
        var workspace = makeWorkspace(searching: "Error")

        expect(
            .navigateSearch(direction),
            on: &workspace,
            effects: [.search(tabID(1), text: "Error", isCaseSensitive: true, direction)]
        )
    }

    @Test func navigatingWithoutATextDoesNothing() {
        var workspace = makeWorkspace(searching: "")

        expect(.navigateSearch(.next), on: &workspace)
    }

    @Test func navigatingWithoutAFindBarDoesNothing() {
        var workspace = makeWorkspace()

        expect(.navigateSearch(.next), on: &workspace)
    }

    @Test func navigatingActsOnTheSelectedTabOnly() {
        var workspace = makeWorkspace(searching: "error")

        workspace.selectedTab = tabID(2)

        expect(.navigateSearch(.next), on: &workspace)
    }

    // MARK: The counter

    @Test func answerFromTheTerminalSetsTheCounter() {
        var workspace = makeWorkspace(searching: "error")

        expect(.searchMatched(tabID(1), text: "error", SearchMatches(index: 2, total: 14)), on: &workspace) {
            $0.tabs[0].search?.matches = SearchMatches(index: 2, total: 14)
        }
    }

    @Test func answerForATextThePersonHasTypedPastIsDropped() {
        var workspace = makeWorkspace(searching: "error")

        expect(.searchMatched(tabID(1), text: "err", SearchMatches(index: 5, total: 20)), on: &workspace)
    }

    @Test func answerForABarThatHasClosedIsDropped() {
        var workspace = makeWorkspace()

        expect(.searchMatched(tabID(1), text: "error", SearchMatches(index: 1, total: 1)), on: &workspace)
    }

    // MARK: Searching for the selection

    @Test func searchingForTheSelectionAsksTheTerminalWhatIsSelected() {
        var workspace = makeWorkspace()

        expect(.searchSelection, on: &workspace, effects: [.readSelection(tabID(1))])
    }

    @Test func selectionBecomesTheSearchTextAndOpensTheBar() {
        var workspace = makeWorkspace()

        expect(
            .selectionRead(tabID(1), "Build failed"),
            on: &workspace,
            effects: [.search(tabID(1), text: "Build failed", isCaseSensitive: true, .latest)]
        ) {
            $0.tabs[0].search = TabSearch(text: "Build failed")
        }
    }

    @Test func selectionReplacesTheTextOfAnOpenSearch() {
        var workspace = makeWorkspace(searching: "error")

        workspace.tabs[0].search?.matches = SearchMatches(index: 1, total: 2)

        expect(
            .selectionRead(tabID(1), "warning"),
            on: &workspace,
            effects: [.search(tabID(1), text: "warning", isCaseSensitive: false, .latest)]
        ) {
            $0.tabs[0].search = TabSearch(text: "warning", matches: nil, focusRequests: 2)
        }
    }

    @Test(arguments: [String?.none, ""])
    func withoutASelectionNothingHappens(selection: String?) {
        var workspace = makeWorkspace()

        expect(.selectionRead(tabID(1), selection), on: &workspace)
    }

    // MARK: Smart case

    @Test(arguments: [("error", false), ("Error", true), ("ERROR", true), ("error 42", false), ("ünïcode", false), ("Über", true), ("", false)])
    func searchIsCaseSensitiveOnlyWhenTheTextHasACapitalLetter(text: String, expected: Bool) {
        #expect(TabSearch(text: text).isCaseSensitive == expected)
    }

    // MARK: What the bar says

    @Test func counterReadsWhereTheMatchIsAmongAll() {
        #expect(SearchMatches(index: 2, total: 14).summary == "2 of 14")
    }

    @Test func counterSaysWhenNothingWasFound() {
        #expect(SearchMatches(index: 0, total: 0).summary == "Not found")
    }

    @Test func counterWithoutACurrentMatchSaysHowManyThereAre() {
        #expect(SearchMatches(index: 0, total: 3).summary == "3 found")
    }

    // MARK: Not kept between launches

    @Test func openSearchIsNotPartOfTheSavedLayout() {
        let plain = WorkspacesState(workspaces: [makeWorkspace()], selection: 1)
        let searching = WorkspacesState(workspaces: [makeWorkspace(searching: "error")], selection: 1)

        #expect(plain.layout == searching.layout)
    }
}
