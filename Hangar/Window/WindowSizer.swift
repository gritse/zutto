//
//  WindowSizer.swift
//  Hangar
//

import SwiftUI

/// Hosts a `WindowSizerView`, which gives the window the size the config asks for.
/// SwiftUI sizes a window only before it is first shown, and then from what it
/// remembers, which the config's size has to win over.
struct WindowSizer: NSViewRepresentable {
    /// The size to give the window, until it has it.
    let grid: WindowGrid?

    let config: Config
    let isSidebarHidden: Bool
    let showsTabStrip: Bool

    /// Called once the window has the size.
    let sized: () -> Void

    func makeNSView(context: Context) -> WindowSizerView {
        WindowSizerView()
    }

    func updateNSView(_ view: WindowSizerView, context: Context) {
        view.request(grid.map {
            WindowSizerView.Request(grid: $0, config: config, isSidebarHidden: isSidebarHidden, showsTabStrip: showsTabStrip, sized: sized)
        })
    }
}

extension View {
    /// Gives the window this view is in the size of the grid, in the config's cells,
    /// once, and calls `sized` when it has it.
    func windowSize(
        _ grid: WindowGrid?,
        config: Config,
        isSidebarHidden: Bool,
        showsTabStrip: Bool,
        sized: @escaping () -> Void
    ) -> some View {
        background(WindowSizer(grid: grid, config: config, isSidebarHidden: isSidebarHidden, showsTabStrip: showsTabStrip, sized: sized))
    }
}
