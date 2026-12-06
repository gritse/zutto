//
//  SearchReducerTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

/// What the find bar of a tab does to the tab's search, and what it asks of the terminal.
struct SearchReducerTests {
    // MARK: Opening and closing

    @Test func startingASearchOpensTheFindBar() {
        var search: TabSearch?

        expect(.start, on: &search) {
            $0 = TabSearch()
        }
    }

    @Test func startingASearchThatIsOpenAsksForTheKeyboardAgainAndKeepsTheText() {
        var search: TabSearch? = TabSearch(text: "error")

        expect(.start, on: &search) {
            $0?.focusRequests = 2
        }
    }

    @Test func endingTheSearchClosesTheBarAndClearsTheMatch() {
        var search: TabSearch? = TabSearch(text: "error")

        expect(.end, on: &search, effects: [.clear]) {
            $0 = nil
        }
    }

    @Test func endingASearchThatIsNotOpenDoesNothing() {
        var search: TabSearch?

        expect(.end, on: &search)
    }

    // MARK: Typing

    @Test func typingSearchesForTheNewestMatch() {
        var search: TabSearch? = TabSearch()

        expect(.textChanged("error"), on: &search, effects: [.find(text: "error", isCaseSensitive: false, .latest)]) {
            $0?.text = "error"
        }
    }

    @Test func typingACapitalLetterMakesTheSearchCaseSensitive() {
        var search: TabSearch? = TabSearch(text: "err")

        expect(.textChanged("Error"), on: &search, effects: [.find(text: "Error", isCaseSensitive: true, .latest)]) {
            $0?.text = "Error"
        }
    }

    @Test func typingForgetsWhereTheLastTextMatched() {
        var search: TabSearch? = TabSearch(text: "err", matches: SearchMatches(index: 2, total: 14))

        expect(.textChanged("erro"), on: &search, effects: [.find(text: "erro", isCaseSensitive: false, .latest)]) {
            $0?.text = "erro"
            $0?.matches = nil
        }
    }

    @Test func emptyingTheTextSearchesForNothingAndClearsTheMatch() {
        var search: TabSearch? = TabSearch(text: "e", matches: SearchMatches(index: 1, total: 3))

        expect(.textChanged(""), on: &search, effects: [.clear]) {
            $0?.text = ""
            $0?.matches = nil
        }
    }

    @Test func sameTextAgainSearchesNothing() {
        var search: TabSearch? = TabSearch(text: "error")

        expect(.textChanged("error"), on: &search)
    }

    @Test func textWithoutAFindBarIsIgnored() {
        var search: TabSearch?

        expect(.textChanged("error"), on: &search)
    }

    // MARK: Going through the matches

    @Test(arguments: [SearchDirection.next, .previous])
    func navigatingGoesToTheNextOrThePreviousMatch(direction: SearchDirection) {
        var search: TabSearch? = TabSearch(text: "Error")

        expect(.navigate(direction), on: &search, effects: [.find(text: "Error", isCaseSensitive: true, direction)])
    }

    @Test func navigatingWithoutATextDoesNothing() {
        var search: TabSearch? = TabSearch()

        expect(.navigate(.next), on: &search)
    }

    @Test func navigatingWithoutAFindBarDoesNothing() {
        var search: TabSearch?

        expect(.navigate(.next), on: &search)
    }

    @Test func thereIsSomethingToGoToOnlyWithASearchText() {
        #expect(TabSearch(text: "error").canNavigate)
        #expect(!TabSearch().canNavigate)
    }

    // MARK: The counter

    @Test func answerFromTheTerminalSetsTheCounter() {
        var search: TabSearch? = TabSearch(text: "error")

        expect(.matched(text: "error", SearchMatches(index: 2, total: 14)), on: &search) {
            $0?.matches = SearchMatches(index: 2, total: 14)
        }
    }

    @Test func answerForATextThePersonHasTypedPastIsDropped() {
        var search: TabSearch? = TabSearch(text: "error")

        expect(.matched(text: "err", SearchMatches(index: 5, total: 20)), on: &search)
    }

    @Test func answerForABarThatHasClosedIsDropped() {
        var search: TabSearch?

        expect(.matched(text: "error", SearchMatches(index: 1, total: 1)), on: &search)
    }

    // MARK: Searching for the selection

    @Test func searchingForTheSelectionAsksTheTerminalWhatIsSelected() {
        var search: TabSearch?

        expect(.useSelection, on: &search, effects: [.readSelection])
    }

    @Test func selectionBecomesTheSearchTextAndOpensTheBar() {
        var search: TabSearch?

        expect(
            .selectionRead("Build failed"),
            on: &search,
            effects: [.find(text: "Build failed", isCaseSensitive: true, .latest)]
        ) {
            $0 = TabSearch(text: "Build failed")
        }
    }

    @Test func selectionReplacesTheTextOfAnOpenSearch() {
        var search: TabSearch? = TabSearch(text: "error", matches: SearchMatches(index: 1, total: 2))

        expect(.selectionRead("warning"), on: &search, effects: [.find(text: "warning", isCaseSensitive: false, .latest)]) {
            $0 = TabSearch(text: "warning", matches: nil, focusRequests: 2)
        }
    }

    @Test(arguments: [String?.none, ""])
    func withoutASelectionNothingHappens(selection: String?) {
        var search: TabSearch?

        expect(.selectionRead(selection), on: &search)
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
}
