//
//  NamePlace.swift
//  Zutto
//

import Observation
import CoreGraphics

/// Where the shown tab's name is in the bar: a notice's title stands under it. An object, so that only that title is
/// drawn anew when it moves, and not the screen.
@Observable
final class NamePlace {
    /// The middle of the name in the window, `nil` until it was drawn. While a tab is swiped to another it stays: the
    /// page goes its own way then.
    private(set) var middle: CGFloat?

    /// The middle of the screen in the window, which no swipe moves.
    var screen: CGFloat?

    /// How far the name is from the middle of the screen.
    var shift: CGFloat {
        guard let middle, let screen else {
            return 0
        }

        return middle - screen
    }

    /// The names that are drawn, two during a swipe, by the turns of their tabs (`TabPager.turns`).
    @ObservationIgnored private var middles: [Int: CGFloat] = [:]

    func name(of turn: Int, isAt middle: CGFloat, shown: Int, isMoving: Bool) {
        middles[turn] = middle

        if !isMoving {
            settle(on: shown)
        }
    }

    /// No swipe is under way any more, and the tab of a turn is shown.
    func settle(on shown: Int) {
        guard let name = middles[shown] else {
            return
        }

        middles = [shown: name]

        if name != middle {
            middle = name
        }
    }
}
