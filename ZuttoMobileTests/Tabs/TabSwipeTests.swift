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

    /// The page that went stayed where the finger had left it, or the gap beside it, while the title flew in.
    @Test func aMadeTabIsDrawnBeforeItMoves() async {
        let made = WorkspaceTab.ID(machine: tabs[0].machine, session: "made")
        let pager = TabPager(tabs[2])

        pager.width = 400
        pager.move(to: -200, among: tabs, canMakeTabs: true)
        pager.lift(distance: -200, speed: 0, makeTab: { made }, leaving: {})

        #expect(pager.neighbour == .tab(made))
        #expect(pager.offset == -200)
        #expect(pager.isTurning)

        #expect(await eventually { !pager.isTurning })
        #expect(pager.tabs.shown == made)
        #expect(pager.offset == 0 && pager.neighbour == nil && !pager.isMoving)
        #expect(pager.turns == 1)
    }

    /// The icon of the tab that came once slid in a second time, when all was at rest.
    @Test func tabThatCameIsKnownByTheNumberItHadAsTheNeighbour() {
        let pager = TabPager(tabs[0])

        pager.width = 400
        pager.move(to: -200, among: tabs, canMakeTabs: true)

        let neighbour = pager.turns + 1

        pager.lift(distance: -200, speed: 0, makeTab: { nil }, leaving: {})

        #expect(pager.tabs.shown == tabs[1])
        #expect(pager.turns == neighbour)
        #expect(pager.neighbour == nil)

        // A swipe that goes back is no turn.
        pager.move(to: -20, among: tabs, canMakeTabs: true)
        pager.lift(distance: -20, speed: 0, makeTab: { nil }, leaving: {})

        #expect(pager.turns == neighbour)
    }

    /// The plus once flew across the screen, from the right to the left: the offset is 0 from
    /// the moment the terminal begins to go back. Without a screen the way back is over at once.
    @Test func whatGoesBackStaysOnItsSide() {
        let pager = TabPager(tabs[2])

        pager.width = 400
        pager.move(to: -100, among: tabs, canMakeTabs: true)
        pager.lift(distance: -100, speed: 0, makeTab: { nil }, leaving: {})

        #expect(pager.offset == 0)
        #expect(!pager.isMoving)
        #expect(pager.distance(ofWidth: 400) == 416)

        // The other side, on the way back too.
        pager.move(to: 100, among: tabs, canMakeTabs: true)
        pager.lift(distance: 100, speed: 0, makeTab: { nil }, leaving: {})

        #expect(pager.offset == 0)
        #expect(pager.distance(ofWidth: 400) == -416)
    }

    /// SwiftUI once never said that the terminal had come: the page stayed out of its place, and no swipe did anything.
    @Test func aTurnEndsWithoutTheEndOfItsAnimation() async {
        var ends: [() -> Void] = []
        let pager = TabPager(tabs[0], animate: EndingAnimation { _, change, end in
            change()
            ends.append(end)
        })

        pager.width = 400
        pager.move(to: -200, among: tabs, canMakeTabs: true)
        pager.lift(distance: -200, speed: 0, makeTab: { nil }, leaving: {})

        // A tab that another Zutto closes just now sends nobody to the list: the next one comes.
        #expect(pager.isTurning && !pager.staysOnlyForItsTab)
        #expect(await eventually { !pager.isTurning })
        #expect(pager.staysOnlyForItsTab)
        #expect(pager.tabs.shown == tabs[1])
        #expect(pager.offset == 0 && pager.neighbour == nil && !pager.isMoving)

        // The end that comes late is not that of the next turn.
        pager.move(to: -200, among: tabs, canMakeTabs: true)
        pager.lift(distance: -200, speed: 0, makeTab: { nil }, leaving: {})
        ends[0]()

        #expect(pager.isTurning)
        #expect(pager.tabs.shown == tabs[1])

        ends[1]()
        #expect(pager.tabs.shown == tabs[2])
        #expect(pager.turns == 2)

        // Nor is the one that was waited for in vain.
        try? await Task.sleep(for: .milliseconds(700))
        #expect(pager.turns == 2)
    }

    /// The tab one swipes from is closed by another Zutto while the finger is down: the list came at once.
    @Test(arguments: [
        (shown: 0, distance: -200.0, leadsTo: 1),
        (shown: 1, distance: 200.0, leadsTo: 0),
        // Lifted back: nothing is there any more, and the list comes.
        (shown: 0, distance: -20.0, leadsTo: 0),
        // The new tab, behind the last one.
        (shown: 2, distance: -200.0, leadsTo: 3),
        (shown: 2, distance: -20.0, leadsTo: 2),
        // Cancelled.
        (shown: 0, distance: 0.0, leadsTo: 0),
    ])
    func aTabClosedUnderTheFingerWaitsForTheLift(shown: Int, distance: Double, leadsTo: Int) async {
        let all = tabs + [WorkspaceTab.ID(machine: tabs[0].machine, session: "made")]
        let pager = TabPager(tabs[shown])

        #expect(pager.staysOnlyForItsTab)
        pager.width = 400
        pager.move(to: distance / 2, among: tabs, canMakeTabs: true)
        #expect(!pager.staysOnlyForItsTab)

        pager.move(to: distance, among: tabs.filter { $0 != tabs[shown] }, canMakeTabs: true)
        #expect(!pager.staysOnlyForItsTab)

        pager.lift(distance: distance, speed: 0, makeTab: { all[3] }, leaving: {})

        // Without a screen the way is over at once, but for the frame a made tab waits.
        #expect(await eventually { pager.staysOnlyForItsTab })
        #expect(pager.tabs.shown == all[leadsTo])
    }

    @Test func aNeighbourThatIsClosedDoesNotCome() {
        let pager = TabPager(tabs[0])

        pager.width = 400
        pager.move(to: -200, among: tabs, canMakeTabs: false)
        #expect(pager.neighbour == .tab(tabs[1]))

        // With the tab one swipes from, and before it.
        pager.move(to: -200, among: [tabs[2]], canMakeTabs: false)
        #expect(pager.neighbour == nil)
    }

    /// It is noted for the next run whenever it is another: at the lift, and never at the end, when the person may be
    /// in the list again.
    @Test(arguments: [-200.0, -20.0])
    func whereATurnLeadsIsKnownAtTheLift(distance: Double) async {
        var ends: [() -> Void] = []
        let pager = TabPager(tabs[0], animate: EndingAnimation { _, change, end in
            change()
            ends.append(end)
        })

        pager.width = 400
        pager.move(to: distance, among: tabs, canMakeTabs: true)
        #expect(pager.destination == tabs[0])

        pager.lift(distance: distance, speed: 0, makeTab: { nil }, leaving: {})

        let destination = distance == -200 ? tabs[1] : tabs[0]

        #expect(pager.destination == destination)
        ends[0]()
        #expect(pager.tabs.shown == destination)
        #expect(pager.destination == destination)
    }

    @Test func theWayBackEndsWithoutTheEndOfItsAnimation() async {
        let pager = TabPager(tabs[0], animate: EndingAnimation { _, change, _ in change() })

        pager.width = 400
        pager.move(to: -20, among: tabs, canMakeTabs: true)
        pager.lift(distance: -20, speed: 0, makeTab: { nil }, leaving: {})

        #expect(pager.isMoving)
        #expect(await eventually { !pager.isMoving && pager.neighbour == nil })
        #expect(pager.tabs.shown == tabs[0])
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
