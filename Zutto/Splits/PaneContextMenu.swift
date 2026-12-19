//
//  PaneContextMenu.swift
//  Zutto
//

import SwiftUI

/// The context menu of a pane, for the pane under the pointer: a new pane beside it,
/// moving it toward a side or out to a tab of its own, and closing it. What would do
/// nothing is greyed out (`PaneMenu`). A program in the terminal that reads the mouse
/// gets the right-click itself, as in Ghostty; the same commands are in the menu bar.
struct PaneContextMenu: View {
    let menu: PaneMenu

    let send: (TabAction) -> Void

    var body: some View {
        Button("Split Right") { send(.split(.right)) }
            .disabled(!menu.splits)
        Button("Split Down") { send(.split(.down)) }
            .disabled(!menu.splits)
        Button("Split Left") { send(.split(.left)) }
            .disabled(!menu.splits)
        Button("Split Up") { send(.split(.up)) }
            .disabled(!menu.splits)

        Divider()

        Button("Move Pane Left") { send(.movePane(.left)) }
            .disabled(!menu.moves.contains(.left))
        Button("Move Pane Right") { send(.movePane(.right)) }
            .disabled(!menu.moves.contains(.right))
        Button("Move Pane Up") { send(.movePane(.up)) }
            .disabled(!menu.moves.contains(.up))
        Button("Move Pane Down") { send(.movePane(.down)) }
            .disabled(!menu.moves.contains(.down))
        Button("Move Pane to New Tab") { send(.movePaneToNewTab) }
            .disabled(!menu.movesToNewTab)

        Divider()

        Button(menu.isInASplit ? "Close Pane" : "Close Tab") { send(.closeRequested) }
    }
}

#Preview {
    Menu("Pane") {
        PaneContextMenu(menu: PaneMenu(splits: true, moves: [.left, .down], movesToNewTab: true, isInASplit: true)) { _ in }
    }
    .padding()
}
