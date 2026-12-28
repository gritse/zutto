//
//  WindowCornerTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoMobile

struct WindowCornerTests {
    @Test(arguments: [("iPhone", false), ("iPod touch", false), ("iPad", true)])
    func theSystemHasTheCornerOnAnIPadAlone(model: String, isTaken: Bool) {
        #expect(WindowCorner.isTaken(on: model) == isTaken)
    }
}
