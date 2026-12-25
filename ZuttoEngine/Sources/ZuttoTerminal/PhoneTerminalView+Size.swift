//
//  PhoneTerminalView+Size.swift
//  ZuttoTerminal
//

#if os(iOS)

internal import SwiftTerm
internal import UIKit
internal import ZuttoClient

// The size a view tells its session, and whether it has one to tell.

extension PhoneTerminalView {
    /// The size of a cell in points, as the library lays its grid out.
    var cellSize: CGSize {
        let grid = terminalDimensions
        let whole = getOptimalFrameSize().size

        return CGSize(width: whole.width / CGFloat(max(grid.cols, 1)), height: whole.height / CGFloat(max(grid.rows, 1)))
    }

    /// Whether the view's bounds hold a terminal: one whole row and two columns. In
    /// less, as under a keyboard in landscape or in a surface laid out with no
    /// height, the library's terminal keeps the smallest grid it has, which is no
    /// size to tell a session: every program in it, and every other Zutto that shows
    /// it, would be cut down to one row.
    var holdsAGrid: Bool {
        let cell = cellSize

        return cell.height > 0 && bounds.height + 0.001 >= cell.height && bounds.width + 0.001 >= 2 * cell.width
    }

    /// Makes a change that gives the terminal another grid in more than one step,
    /// as another font and then the frame that holds whole rows of it, and tells the
    /// session the grid there is at the end, once: a program draws once for it.
    ///
    /// Nothing is told when the grid is the one it was: a view that is put on screen
    /// in the size its session was told before the paint tells it no second time.
    func changingItsSizeOnce(_ change: () -> Void) {
        let before = terminalSize

        tellsEachSize = false
        change()
        tellsEachSize = true

        if terminalSize != before {
            tellSize()
        }
    }

    /// Tells the session the size the view's terminal has now, and the grid, if the
    /// bounds hold a terminal.
    func tellSize() {
        guard holdsAGrid else {
            return
        }

        let grid = terminalDimensions

        onResize()
        onGrid(grid.cols, grid.rows)
    }
}

#endif
