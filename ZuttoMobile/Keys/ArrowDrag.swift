//
//  ArrowDrag.swift
//  Zutto
//

import CoreGraphics
import ZuttoEngine

/// The rules of a finger on the arrow pad. The middle is where it touched. It is held for a
/// moment before it presses anything, and where it is by then counts: a quick touch presses
/// nothing, and one that moves on at once loses nothing. Out of the middle it presses the arrow of its
/// side once, and nothing follows while it stays there. Back a little and out again presses
/// it again, as often as the finger does so. Far out the arrow is pressed on and on.
struct ArrowDrag: Equatable {
    /// How long the finger is held before it can press anything.
    static let hold = Duration.milliseconds(200)

    /// How far from the middle the finger presses its first arrow, or one of another side.
    static let out: CGFloat = 48

    /// How far it goes back, and out again, for the next press.
    static let step: CGFloat = 24

    /// From where the arrow is pressed on and on, and where that ends on the way back: not at
    /// one place, or a finger that trembles there would begin again and again. To the right
    /// the screen ends 78 points from the pad's middle, so it is less there, and a little
    /// less to the left, as a thumb reaches less far to the side than up and down.
    static func far(toward arrow: TerminalInput) -> CGFloat {
        switch arrow {
        case .right: 62
        case .left: 110
        default: 144
        }
    }

    static func near(toward arrow: TerminalInput) -> CGFloat {
        switch arrow {
        case .right: 54
        case .left: 92
        default: 120
        }
    }

    /// Whether the finger was held long enough.
    private(set) var isHeld = false

    /// Where the finger was last.
    private var last = CGSize.zero

    /// The side the finger is on; `nil` before it went to one.
    private(set) var arrow: TerminalInput?

    /// Whether the arrow is pressed on and on.
    private(set) var isRepeating = false

    /// Whether the finger went back since the last press, so that the way out is the next.
    private var isBack = false

    /// Where the finger turned last: the farthest place since a press, or the nearest since
    /// it went back.
    private var turn: CGFloat = 0

    /// The finger was held on the pad: from here on it presses arrows. The one it presses
    /// by where it is already.
    mutating func finishHold() -> TerminalInput? {
        isHeld = true

        return move(to: last)
    }

    /// The finger went somewhere, seen from where it touched. The arrow that is pressed by it.
    mutating func move(to place: CGSize) -> TerminalInput? {
        last = place

        guard isHeld else {
            return nil
        }

        guard let arrow else {
            return begin(at: place)
        }

        let distance = Self.distance(of: place, toward: arrow)

        // To another side, straight or through the middle.
        if let other = Self.side(of: place), other != arrow, Self.distance(of: place, toward: other) >= max(distance, 0) + Self.step {
            return begin(at: place)
        }

        if isRepeating {
            if distance < Self.near(toward: arrow) {
                isRepeating = false
                isBack = false
                turn = distance
            }

            return nil
        }

        if distance >= Self.far(toward: arrow) {
            isRepeating = true

            return nil
        }

        if isBack {
            turn = min(turn, distance)

            guard distance - turn >= Self.step else {
                return nil
            }

            isBack = false
            turn = distance

            return arrow
        }

        turn = max(turn, distance)

        if turn - distance >= Self.step {
            isBack = true
            turn = distance
        }

        return nil
    }

    /// How long the pause is before a press of many in a row: slow at first, and faster with
    /// each.
    static func pause(before press: Int) -> Duration {
        let first = 280.0
        let last = 55.0
        var pause = first

        for _ in 0..<press where pause > last {
            pause *= 0.85
        }

        return .milliseconds(max(pause, last))
    }

    private mutating func begin(at place: CGSize) -> TerminalInput? {
        guard let side = Self.side(of: place) else {
            return nil
        }

        arrow = side
        isRepeating = false
        isBack = false
        turn = Self.distance(of: place, toward: side)

        return side
    }

    /// The side a place is on, or `nil` for one in the middle.
    private static func side(of place: CGSize) -> TerminalInput? {
        guard max(abs(place.width), abs(place.height)) >= out else {
            return nil
        }

        if abs(place.width) > abs(place.height) {
            return place.width < 0 ? .left : .right
        }

        return place.height < 0 ? .up : .down
    }

    private static func distance(of place: CGSize, toward arrow: TerminalInput) -> CGFloat {
        switch arrow {
        case .left: -place.width
        case .right: place.width
        case .up: -place.height
        default: place.height
        }
    }
}
