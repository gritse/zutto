//
//  TerminalSessions+Delegate.swift
//  Hangar
//

import SwiftTerm

// What SwiftTerm tells about a terminal, passed on as events. What an event means is
// decided by the tabs reducer, not here.

extension TerminalSessions: LocalProcessTerminalViewDelegate {
    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        guard let tab = (source as? HangarTerminalView)?.tabID else {
            return
        }

        onEvent(tab, .titleChanged(title))
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        guard let terminal = source as? HangarTerminalView, let tab = terminal.tabID else {
            return
        }

        let ranFor = terminal.shellStartedAt.map { ContinuousClock.now - $0 }

        onEvent(tab, .exited(code: exitCode, ranFor: ranFor))
    }
}
