//
//  TerminalSizeTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

struct TerminalSizeTests {
    @Test func ptyIsToldTheCellsAndThePixelsTheyCover() {
        let size = TerminalSize(cols: 120, rows: 40, cellWidth: 16, cellHeight: 36).winsize

        #expect(size.ws_col == 120)
        #expect(size.ws_row == 40)
        #expect(size.ws_xpixel == 1920)
        #expect(size.ws_ypixel == 1440)
    }

    @Test func sizeWithoutTheSizeOfACellCoversNoPixels() {
        let size = TerminalSize(cols: 120, rows: 40, cellWidth: 0, cellHeight: 0).winsize

        #expect(size.ws_xpixel == 0)
        #expect(size.ws_ypixel == 0)
    }

    /// A pty counts in 16 bits. What does not fit is told as the largest number.
    @Test func pixelsBeyondWhatAPtyCountsAreTheLargestItCounts() {
        let size = TerminalSize(cols: 4096, rows: 4096, cellWidth: 4096, cellHeight: 17).winsize

        #expect(size.ws_col == 4096)
        #expect(size.ws_xpixel == .max)
        #expect(size.ws_ypixel == .max)
    }

    /// Numbers whose product no `Int` holds give a size all the same.
    @Test func numbersOfAnySizeGiveASize() {
        let huge = TerminalSize(cols: .max, rows: .max, cellWidth: .max, cellHeight: 2).winsize
        let negative = TerminalSize(cols: -5, rows: .min, cellWidth: .max, cellHeight: .min).winsize

        #expect(huge.ws_col == .max)
        #expect(huge.ws_xpixel == .max)
        #expect(huge.ws_ypixel == .max)
        #expect(negative.ws_col == 0)
        #expect(negative.ws_row == 0)
        #expect(negative.ws_xpixel == 0)
        #expect(negative.ws_ypixel == 0)
    }
}
