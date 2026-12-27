//
//  RefusedInputs.swift
//  Zutto
//

import ZuttoEngine

/// The keys a tab's terminal refused, as while its connection proves itself: what is typed
/// then is dropped, and the finger is to feel that it did not count.
struct RefusedInputs: Equatable {
    let tab: WorkspaceTab.ID
    let count: Int

    init(tab: WorkspaceTab.ID, count: Int) {
        self.tab = tab
        self.count = count
    }

    init(of terminal: TabTerminal) {
        self.init(tab: terminal.id, count: terminal.refusedInputs)
    }

    /// Whether a key was refused since. Another tab's terminal in its place refused none.
    func areMore(than old: RefusedInputs) -> Bool {
        tab == old.tab && count > old.count
    }
}
