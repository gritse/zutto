//
//  TabSwipe.swift
//  Zutto
//

import CoreGraphics
import ZuttoEngine

/// The rules of a swipe on the title, as on Safari's address: to the left it leads to the
/// next tab and behind the last one to a new one, to the right to the one before.
enum TabSwipe {
    /// What comes from the side while the terminal goes.
    enum Neighbour: Equatable {
        case tab(WorkspaceTab.ID)

        /// A tab that is only made when the finger lifts.
        case new
    }

    /// What a swipe leads to; `nil`: nothing is there.
    static func neighbour(of tab: WorkspaceTab.ID, in tabs: [WorkspaceTab.ID], canMakeTabs: Bool, toward distance: CGFloat) -> Neighbour? {
        guard distance != 0, let place = tabs.firstIndex(of: tab) else {
            return nil
        }

        let other = distance < 0 ? place + 1 : place - 1

        if tabs.indices.contains(other) {
            return .tab(tabs[other])
        }

        return distance < 0 && canMakeTabs ? .new : nil
    }

    /// How far the terminal goes with the finger: less where nothing comes.
    static func offset(distance: CGFloat, hasNeighbour: Bool) -> CGFloat {
        hasNeighbour ? distance : distance / 5
    }

    /// Whether the neighbour comes when the finger lifts: the terminal went far enough, or
    /// was flung, and was not on its way back. A new tab starts a shell on the machine, so
    /// it wants a longer way and is not made by a quick swipe that went one tab too far.
    static func turns(to neighbour: Neighbour, distance: CGFloat, speed: CGFloat, width: CGFloat) -> Bool {
        let speed = distance < 0 ? -speed : speed

        guard distance != 0, speed > -100 else {
            return false
        }

        switch neighbour {
        case .tab: return abs(distance) > width * 0.3 || speed > 400
        case .new: return abs(distance) > width * 0.4
        }
    }
}
