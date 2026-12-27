//
//  KeyboardPlace.swift
//  Zutto
//

import ZuttoEngine

/// Whether the terminal that is shown has the keyboard, and which tab's it is.
struct KeyboardPlace: Equatable {
    let tab: WorkspaceTab.ID
    let isInTerminal: Bool

    init(tab: WorkspaceTab.ID, isInTerminal: Bool) {
        self.tab = tab
        self.isInTerminal = isInTerminal
    }

    init(of terminal: TabTerminal) {
        self.init(tab: terminal.id, isInTerminal: terminal.isFocused)
    }
}
