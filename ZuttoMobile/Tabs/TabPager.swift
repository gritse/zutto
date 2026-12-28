//
//  TabPager.swift
//  Zutto
//

import Observation
import SwiftUI
import ZuttoEngine

/// The tab a terminal's screen shows, and the way to the one beside it under a finger. An
/// object, so that a step of the finger draws the two terminals and the two titles alone,
/// and that the titles, which are the bar's, change in the same moment as the terminals.
@Observable
final class TabPager {
    /// Between two terminals while one goes and the other comes.
    static let gap: CGFloat = 16

    var tabs: OpenTabs

    /// The terminal's width.
    var width: CGFloat = 0

    /// How far the terminal was moved, below zero to the left, and what comes with it.
    private(set) var offset: CGFloat = 0
    private(set) var neighbour: TabSwipe.Neighbour?

    /// Whether the neighbour is at the right, the terminal having gone to the left. Kept
    /// until all is at rest and not read off the offset, which is 0 from the moment the
    /// terminal begins to go back: what flies back would change sides on its way.
    private(set) var isNeighbourAtRight = true

    /// Whether the terminal is out of its place, under a finger or on its way.
    private(set) var isMoving = false

    /// How many times another tab came. What is drawn of the tab that is shown is known by
    /// this number, and of its neighbour by the next: so what came stays as it is when it
    /// is the shown one, and is not drawn anew in the place of what went.
    private(set) var turns = 0

    /// How the offset changes: `nil` under the finger.
    private(set) var animation: Animation?

    /// Whether the neighbour is on its way without the finger.
    private(set) var isTurning = false

    /// Told at once when the finger lifted and another tab is on its way, `true`, and once that is over: from the
    /// first moment on what is typed is not meant for the tab that is left, which still has the keyboard.
    @ObservationIgnored var onTurn: (_ left: WorkspaceTab.ID, _ isOnTheWay: Bool) -> Void = { _, _ in }

    @ObservationIgnored private let animate: EndingAnimation

    /// The workspace's tabs as they were with the shown one last, which may be closed under the finger.
    @ObservationIgnored private var known: [WorkspaceTab.ID] = []

    init(_ tab: WorkspaceTab.ID, animate: EndingAnimation = EndingAnimation()) {
        tabs = OpenTabs(tab)
        self.animate = animate
    }

    /// Whether the screen is there for the shown tab alone, and goes with it when it is closed: not while the cards
    /// are shown, nor while a finger may still bring another tab, or one is on its way.
    var staysOnlyForItsTab: Bool {
        tabs.phase == .page && !isMoving
    }

    /// The tab that is shown, or the one that comes once the finger lifted. Noted for the next run: noted only at the
    /// turn's end, it was opened again for a person who had gone back to the list meanwhile.
    var destination: WorkspaceTab.ID {
        if isTurning, case .tab(let next) = neighbour {
            return next
        }

        return tabs.shown
    }

    /// The part of the way that is done, from -1, the next tab is there, to 1, the one
    /// before is.
    var progress: CGFloat {
        width > 0 ? offset / (width + Self.gap) : 0
    }

    /// Whether a new tab is made if the finger lifts now.
    var isMakingTab: Bool {
        neighbour == .new && TabSwipe.turns(to: .new, distance: offset, speed: 0, width: width)
    }

    /// - Parameter all: The workspace's tabs, without the shown one once it is closed: what comes beside it is still
    ///   what was there.
    func move(to distance: CGFloat, among all: [WorkspaceTab.ID], canMakeTabs: Bool) {
        guard !isTurning else {
            return
        }

        if all.contains(tabs.shown) {
            known = all
        }

        // Where the finger began the terminal is in its place, on neither side.
        if distance != 0 {
            isNeighbourAtRight = distance < 0
        }

        isMoving = true
        animation = nil
        neighbour = TabSwipe.neighbour(of: tabs.shown, in: known, canMakeTabs: canMakeTabs, toward: distance)

        if case .tab(let id) = neighbour, !all.contains(id) {
            neighbour = nil
        }

        offset = TabSwipe.offset(distance: distance, hasNeighbour: neighbour != nil)
    }

    /// The finger lifted: the neighbour comes all the way, or the terminal goes back.
    ///
    /// - Parameters:
    ///   - makeTab: Makes the new tab; `nil` when it cannot be made.
    ///   - leaving: Called before the terminal leaves the screen.
    func lift(distance: CGFloat, speed: CGFloat, makeTab: () -> WorkspaceTab.ID?, leaving: () -> Void) {
        guard !isTurning else {
            return
        }

        guard let neighbour, TabSwipe.turns(to: neighbour, distance: distance, speed: speed, width: width),
              let next = tab(of: neighbour, makeTab: makeTab)
        else {
            goBack()

            return
        }

        // Not asked again at the end: the menu can show a third tab meanwhile.
        let left = tabs.shown

        leaving()
        onTurn(left, true)
        isTurning = true

        guard neighbour == .new else {
            turn(from: left, to: next, distance: distance)

            return
        }

        // What comes is drawn as the made tab first, and moves a frame later. With both in one update SwiftUI left a
        // page standing where the finger had it, or the gap beside it, until the turn was over.
        self.neighbour = .tab(next)

        Task {
            try? await Task.sleep(for: .milliseconds(20))
            turn(from: left, to: next, distance: distance)
        }
    }

    private func turn(from left: WorkspaceTab.ID, to next: WorkspaceTab.ID, distance: CGFloat) {
        settle(at: distance < 0 ? -width - Self.gap : width + Self.gap) {
            self.tabs.show(next)
            self.turns += 1
            self.animation = nil
            self.offset = 0
            self.neighbour = nil
            self.isTurning = false
            self.isMoving = false

            // Only once the surface was handed the other tab.
            Task {
                self.onTurn(left, false)
            }
        }
    }

    /// How far the neighbour is from the terminal, for a screen of a width.
    func distance(ofWidth width: CGFloat) -> CGFloat {
        isNeighbourAtRight ? width + Self.gap : -width - Self.gap
    }

    private func tab(of neighbour: TabSwipe.Neighbour, makeTab: () -> WorkspaceTab.ID?) -> WorkspaceTab.ID? {
        switch neighbour {
        case .tab(let tab): tab
        case .new: makeTab()
        }
    }

    private func goBack() {
        settle(at: 0) {
            // Another swipe may have begun meanwhile.
            if self.offset == 0, !self.isTurning {
                self.neighbour = nil
                self.isMoving = false
            }
        }
    }

    private func settle(at end: CGFloat, then done: @escaping () -> Void) {
        let settling = Animation.snappy(duration: 0.25)

        animation = settling

        animate(settling, limit: .milliseconds(500)) {
            offset = end
        } completion: {
            done()
        }
    }
}
