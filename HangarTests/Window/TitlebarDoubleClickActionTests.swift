//
//  TitlebarDoubleClickActionTests.swift
//  HangarTests
//

import Testing
@testable import HangarKit

struct TitlebarDoubleClickActionTests {
    @Test(arguments: [
        ("Fill", TitlebarDoubleClickAction.zoom),
        ("Maximize", .zoom),
        ("Minimize", .minimize),
        ("None", .nothing),
    ])
    func systemSettingChoosesTheAction(value: String, expected: TitlebarDoubleClickAction) {
        #expect(TitlebarDoubleClickAction(defaultsValue: value) == expected)
    }

    @Test func systemThatNeverChangedTheSettingZooms() {
        #expect(TitlebarDoubleClickAction(defaultsValue: nil) == .zoom)
    }
}
