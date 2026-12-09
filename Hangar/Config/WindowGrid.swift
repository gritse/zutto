//
//  WindowGrid.swift
//  Hangar
//

import CoreGraphics

/// The size the window opens at, in the terminal's columns and rows, from Ghostty's
/// `window-width` and `window-height`. As in Ghostty, both are given or neither counts,
/// and a grid smaller than 10 columns by 4 rows is made that large.
nonisolated struct WindowGrid: Equatable, Sendable {
    static let minimumColumns = 10
    static let minimumRows = 4

    let columns: Int
    let rows: Int

    /// `nil` unless both are more than 0.
    init?(columns: Int, rows: Int) {
        guard columns > 0, rows > 0 else {
            return nil
        }

        self.columns = max(columns, Self.minimumColumns)
        self.rows = max(rows, Self.minimumRows)
    }

    /// The size of the window's content that gives the terminal this grid, in points.
    ///
    /// - Parameters:
    ///   - cell: The size of one of the terminal's cells.
    ///   - padding: The space between the text and the pane's edge, on each side.
    ///   - chrome: What the window shows beside and above the terminal: the sidebar's
    ///     width, and the title bar's height when the content runs under it.
    func contentSize(cell: CGSize, padding: CGSize, chrome: CGSize) -> CGSize {
        CGSize(
            width: CGFloat(columns) * cell.width + 2 * padding.width + chrome.width,
            height: CGFloat(rows) * cell.height + 2 * padding.height + chrome.height
        )
    }
}
