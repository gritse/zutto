//
//  RowKeyTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
@testable import ZuttoEngine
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

    @Test func keySaysWhetherItCounted() {
        #expect(RowKey.escape.press(in: .preview()))
        #expect(RowKey.tilde.press(in: .preview()))
        #expect(RowKey.control.press(in: .preview()))

        // Nothing covers the terminal, and its connection is being proven.
        let doubted = TabTerminal.preview(isConnectionInDoubt: true)

        #expect(doubted.cover == nil)
        #expect(!RowKey.escape.press(in: doubted))
        #expect(!RowKey.tilde.press(in: doubted))
        #expect(doubted.refusedInputs == 2)
    }

    @Test func keyThatWouldBeRefusedLooksSo() throws {
        #expect(try picture(of: .preview()) == picture(of: .preview()))
        #expect(try picture(of: .preview()) != picture(of: .preview(isConnectionInDoubt: true)))
    }

    private func picture(of terminal: TabTerminal) throws -> Data {
        let image = ImageRenderer(content: RowKeyButton(key: .escape, terminal: terminal)).uiImage

        return try #require(image?.pngData())
    }
}
