//
//  WindowGridTests.swift
//  HangarTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Hangar

/// The size the window opens at from `window-width` and `window-height`, in cells, as
/// Ghostty reads them.
@MainActor
struct WindowGridTests {
    @Test func bothGivenMakeAGrid() {
        let config = Config(values: ["window-width": ["100"], "window-height": ["30"]])

        #expect(config.windowGrid == WindowGrid(columns: 100, rows: 30))
        #expect(config.windowGrid?.columns == 100)
        #expect(config.windowGrid?.rows == 30)
    }

    @Test(arguments: [
        ["window-width": ["100"]],
        ["window-height": ["30"]],
        ["window-width": ["100"], "window-height": ["0"]],
        ["window-width": ["0"], "window-height": ["30"]],
        ["window-width": ["100"], "window-height": ["thirty"]],
        ["window-width": ["100"], "window-height": ["-30"]],
        ["window-width": ["100.5"], "window-height": ["30"]],
        ["window-width": ["100"], "window-height": [""]],
    ])
    func oneAloneOrUnreadableIsNoGrid(values: [String: [String]]) {
        #expect(Config(values: values).windowGrid == nil)
    }

    @Test func noGridByDefault() {
        #expect(Config().windowGrid == nil)
    }

    @Test func gridIsAtLeastTenColumnsByFourRows() {
        let grid = Config(values: ["window-width": ["3"], "window-height": ["1"]]).windowGrid

        #expect(grid?.columns == 10)
        #expect(grid?.rows == 4)
    }

    @Test func contentIsTheCellsWithPaddingOnEachSideAndTheChrome() {
        let grid = WindowGrid(columns: 100, rows: 30)

        let size = grid?.contentSize(
            cell: CGSize(width: 8, height: 17),
            padding: CGSize(width: 10, height: 6),
            chrome: CGSize(width: 200, height: 28)
        )

        #expect(size == CGSize(width: 100 * 8 + 2 * 10 + 200, height: 30 * 17 + 2 * 6 + 28))
    }

    /// The cell Hangar sizes the window with is the one the terminal lays its text out in.
    @Test(arguments: [nil, "18", "9.5"])
    func cellIsTheTerminalsOwn(fontSize: String?) {
        let config = Config(values: fontSize.map { ["font-size": [$0]] } ?? [:])
        let view = TerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))

        view.font = config.font

        let cell = config.cellSize(backingScale: NSScreen.main?.backingScaleFactor ?? 1)
        let cells = view.terminalDimensions
        let optimal = view.getOptimalFrameSize()

        #expect(optimal.height == CGFloat(cells.rows) * cell.height)

        // With scroll bars that always show, the terminal keeps room for one beside the text.
        if NSScroller.preferredScrollerStyle == .overlay {
            #expect(optimal.width == CGFloat(cells.cols) * cell.width)
        }
    }
}
