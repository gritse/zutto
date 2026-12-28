//
//  WindowCornerTests.swift
//  ZuttoMobileTests
//

import CoreGraphics
import Testing
@testable import ZuttoMobile

struct WindowCornerTests {
    @Test(arguments: [("iPhone", false), ("iPod touch", false), ("iPad", true)])
    func theSystemHasTheCornerOnAnIPadAlone(model: String, isTaken: Bool) {
        #expect(WindowCorner.isTaken(on: model) == isTaken)
    }

    /// Upright it goes above the buttons, turned it ends before them, and over the keyboard it is as wide as the window. What
    /// the system has at the bottom for a keyboard of keys counts for what it is.
    @Test(arguments: [
        (0, false, 76, 0), (20, false, 56, 0), (69, false, 7, 0), (264, false, 0, 0), (398, false, 0, 0),
        (0, true, 0, 76), (20, true, 0, 76), (69, true, 0, 76), (264, true, 0, 0),
    ] as [(CGFloat, Bool, CGFloat, CGFloat)])
    func aBarKeepsClearOfTheButtonsWhileNoKeyboardIsUp(inset: CGFloat, isTurned: Bool, below: CGFloat, beside: CGFloat) {
        let room = WindowCorner.room(above: inset, isTurned: isTurned, isTaken: true)

        #expect(room == WindowCorner.Room(below: below, beside: beside))
        #expect(WindowCorner.room(above: inset, isTurned: isTurned, isTaken: false) == WindowCorner.Room())
    }
}
