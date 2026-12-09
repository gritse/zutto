//
//  WindowSizerView+Request.swift
//  Hangar
//

extension WindowSizerView {
    /// What the window is to be sized for: the grid, the settings its cells and padding
    /// come from, and what shows beside and above the terminal.
    struct Request {
        let grid: WindowGrid
        let config: Config

        /// Whether the sidebar is hidden. Shown, its width counts.
        let isSidebarHidden: Bool

        /// Whether the selected workspace shows its tab strip, whose height counts.
        let showsTabStrip: Bool

        /// Called once the window has the size, or would have but is full screen.
        let sized: () -> Void
    }
}
