//
//  RowKeyTests.swift
//  ZuttoMobileTests
//

import Testing
import ZuttoEngine
@testable import ZuttoMobile

/// The keys of the row above the keyboard.
@MainActor
struct RowKeyTests {
    @Test func modifierIsHeldAndLetGoByASecondTapAndSeveralAreHeldTogether() {
        let terminal = TabTerminal.preview()

        RowKey.control.press(in: terminal)
        RowKey.shift.press(in: terminal)

        #expect(terminal.heldModifiers == [.control, .shift])

        RowKey.control.press(in: terminal)

        #expect(terminal.heldModifiers == .shift)
    }

    @Test func everyKeyShowsASymbolOrAText() {
        for key in RowKey.allCases {
            #expect((key.symbol == nil) != key.text.isEmpty, "\(key)")
        }
    }
}
