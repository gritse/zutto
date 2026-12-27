//
//  TabSwipeTests.swift
//  ZuttoMobileTests
//

import CoreGraphics
import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// Where a swipe on the title leads.
@MainActor
struct TabSwipeTests {
    private let tabs = ["one", "two", "three"].map { WorkspaceTab.ID(machine: Machine.ID(rawValue: "machine"), session: $0) }

    @Test func leftLeadsToTheNextTabAndRightToTheOneBefore() {
        #expect(neighbour(of: tabs[1], toward: -10) == .tab(tabs[2]))
        #expect(neighbour(of: tabs[1], toward: 10) == .tab(tabs[0]))
    }

    @Test func newTabComesBehindTheLastOneWhereOneCanBeMade() {
        #expect(neighbour(of: tabs[2], toward: -10) == .new)
        #expect(neighbour(of: tabs[2], canMakeTabs: false, toward: -10) == nil)
    }

    @Test func nothingComesBeforeTheFirstTab() {
        #expect(neighbour(of: tabs[0], toward: 10) == nil)
        #expect(TabSwipe.neighbour(of: tabs[0], in: [], canMakeTabs: true, toward: -10) == nil)
    }

    /// It starts a shell on the machine.
    @Test func newTabWantsALongWayAndNoFling() {
        #expect(TabSwipe.turns(to: .new, distance: -200, speed: 0, width: 400))
        #expect(!TabSwipe.turns(to: .new, distance: -130, speed: 0, width: 400))
        #expect(!TabSwipe.turns(to: .new, distance: -130, speed: -2000, width: 400))
        #expect(!TabSwipe.turns(to: .new, distance: -200, speed: 500, width: 400))
    }

    @Test func newTabIsMadeOnlyAsTheFingerLiftsFarEnough() {
        let pager = TabPager(tabs[2])
        var made = 0

        pager.width = 400
        pager.move(to: -100, among: tabs, canMakeTabs: true)

        #expect(!pager.isMakingTab)

        pager.lift(distance: -100, speed: 0, makeTab: { made += 1; return nil }, leaving: {})

        #expect(made == 0)

        pager.move(to: -200, among: tabs, canMakeTabs: true)

        #expect(pager.isMakingTab)
        #expect(made == 0)

        // It cannot be made: the terminal goes back.
        pager.lift(distance: -200, speed: 0, makeTab: { made += 1; return nil }, leaving: {})

        #expect(made == 1)
        #expect(!pager.isTurning)
        #expect(pager.tabs.shown == tabs[2])
    }

    @Test(arguments: [
        (distance: -150.0, speed: 0.0, turns: true),
        (distance: 150.0, speed: 0.0, turns: true),
        (distance: -50.0, speed: 0.0, turns: false),
        (distance: -50.0, speed: -900.0, turns: true),
        (distance: 50.0, speed: 900.0, turns: true),
        // The finger went back before it lifted.
        (distance: -150.0, speed: 500.0, turns: false),
        (distance: 150.0, speed: -500.0, turns: false),
        (distance: 0.0, speed: 900.0, turns: false),
    ])
    func swipeTurnsOnlyWhenItGoesFarOrFast(distance: Double, speed: Double, turns: Bool) {
        #expect(TabSwipe.turns(to: .tab(tabs[0]), distance: distance, speed: speed, width: 400) == turns)
    }

    private func neighbour(of tab: WorkspaceTab.ID, canMakeTabs: Bool = true, toward distance: CGFloat) -> TabSwipe.Neighbour? {
        TabSwipe.neighbour(of: tab, in: tabs, canMakeTabs: canMakeTabs, toward: distance)
    }
}
