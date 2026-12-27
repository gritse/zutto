//
//  CardSwipe.swift
//  Zutto
//

import CoreGraphics

/// The rule of a swipe that closes a card: to the left, far enough or flung.
enum CardSwipe {
    /// - Parameters:
    ///   - distance: How far the card was moved, below zero to the left.
    ///   - speed: How fast it went as the finger lifted, in points a second.
    static func closes(distance: CGFloat, speed: CGFloat, width: CGFloat) -> Bool {
        // One that is on its way back when the finger lifts is a change of mind.
        guard distance < 0, speed < 100 else {
            return false
        }

        return -distance > width * 0.4 || speed < -600
    }
}
