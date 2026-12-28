//
//  OpenTabsTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// Which tab the way back from the cards leads to.
@MainActor
struct OpenTabsTests {
    private let one = Self.tab("one")
    private let two = Self.tab("two")
    private let three = Self.tab("three")

    @Test func wayBackLeadsToTheTabTheCardsWereOpenedFrom() {
        var tabs = Self.cards(from: two)

        tabs.leaveCards()

        #expect(tabs.shown == two)
        #expect(tabs.phase == .leaving)
    }

    @Test func chosenCardIsTheTabThatIsShown() {
        var tabs = Self.cards(from: two)

        tabs.leaveCards(for: three)
        tabs.finishLeaving()

        #expect(tabs.shown == three)
        #expect(tabs.phase == .page)
    }

    /// Two quick taps on + made two tabs, each with a shell on the machine.
    @Test func onlyOneTabIsMadeBeforeTheCardsAreLeft() {
        var tabs = OpenTabs(one)

        #expect(!tabs.canMakeTab)
        tabs.openCards()
        #expect(!tabs.canMakeTab)
        tabs.finishOpening()
        #expect(tabs.canMakeTab)

        tabs.leaveCards(for: two)
        #expect(!tabs.canMakeTab)
    }

    @Test func neighbourIsTheTabBesideItAndNoneAtTheEnds() {
        let all = [one, two, three]
        var tabs = OpenTabs(two)

        #expect(tabs.neighbour(among: all, forward: true) == three)
        #expect(tabs.neighbour(among: all, forward: false) == one)

        tabs.show(three)
        #expect(tabs.neighbour(among: all, forward: true) == nil)
        #expect(tabs.neighbour(among: [], forward: false) == nil)

        tabs.openCards()
        #expect(tabs.neighbour(among: all, forward: false) == nil)
    }

    @Test func tabAfterAClosedOneTakesItsPlace() {
        var tabs = Self.cards(from: two)

        tabs.tabsChanged(from: [one, two, three], to: [one, three])

        // The terminal behind the cards changes only once they are left.
        #expect(tabs.shown == two)
        #expect(tabs.chosen == three)
    }

    @Test func tabBeforeAClosedLastOneTakesItsPlace() {
        var tabs = Self.cards(from: three)

        tabs.tabsChanged(from: [one, two, three], to: [one, two])

        #expect(tabs.chosen == two)
    }

    @Test func closingAnotherTabChangesNothing() {
        var tabs = Self.cards(from: two)
        let before = tabs

        tabs.tabsChanged(from: [one, two, three], to: [two, three])

        #expect(tabs == before)
    }

    /// Two quick taps on two cards.
    @Test func cardIsChosenOnce() {
        var tabs = Self.cards(from: one)

        tabs.leaveCards(for: two)
        tabs.leaveCards(for: three)

        #expect(tabs.shown == two)
    }

    private static func cards(from tab: WorkspaceTab.ID) -> OpenTabs {
        var tabs = OpenTabs(tab)

        tabs.openCards()
        tabs.finishOpening()

        return tabs
    }

    private static func tab(_ name: String) -> WorkspaceTab.ID {
        WorkspaceTab.ID(machine: Machine.ID(rawValue: "machine"), session: name)
    }
}
