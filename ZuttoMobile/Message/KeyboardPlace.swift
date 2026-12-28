//
//  KeyboardPlace.swift
//  Zutto
//

import ZuttoEngine

/// Whether the terminal that is shown has the keyboard, how often the person went there with a
/// tap, and which tab's it is.
struct KeyboardPlace: Equatable {
    let tab: WorkspaceTab.ID
    let isInTerminal: Bool
    let taps: Int

    init(tab: WorkspaceTab.ID, isInTerminal: Bool, taps: Int = 0) {
        self.tab = tab
        self.isInTerminal = isInTerminal
        self.taps = taps
    }

    init(of terminal: TabTerminal) {
        self.init(tab: terminal.id, isInTerminal: terminal.isFocused, taps: terminal.taps)
    }
}
