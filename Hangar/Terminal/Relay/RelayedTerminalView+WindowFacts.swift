//
//  RelayedTerminalView+WindowFacts.swift
//  Hangar
//

import AppKit
import SwiftTerm

extension RelayedTerminalView {
    /// What the window knows and the tab's headless terminal answers from: the colors
    /// the view is styled with, and the size of its cells. `nil` before the view has a
    /// config.
    var windowFacts: WindowFacts? {
        guard let config else {
            return nil
        }

        // SwiftTerm's view does not say how large its cells are, except as the terminal
        // delegate it also is, to a terminal that asks. It answers the same whichever
        // terminal asks (`MacTerminalView.swift` 4926 at `6d86d9f`), so one that only
        // stands in for the asker will do.
        let cell = cellSizeInPixels(source: Self.asker)

        var facts: WindowFacts?

        // The system colors a config falls back to take the value they have in the
        // view's appearance, as they do when the view is styled.
        effectiveAppearance.performAsCurrentDrawingAppearance {
            facts = WindowFacts(
                foreground: Color(config.foreground),
                background: Color(config.background),
                palette: config.palette,
                cellWidth: cell?.width ?? 0,
                cellHeight: cell?.height ?? 0
            )
        }

        return facts
    }

    /// A terminal that stands in for whoever asks the view how large a cell is.
    private static let asker = Terminal(delegate: RelayScreenHost())
}
