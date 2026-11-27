//
//  TerminalSession+Delegate.swift
//  Hangar
//

import SwiftTerm

// What SwiftTerm tells about the terminal, passed on as events. What an event means is
// decided by the tabs reducer, not here.

extension TerminalSession: LocalProcessTerminalViewDelegate {
    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        onEvent(tab, .titleChanged(title))
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    /// A program that speaks the status protocol, OSC 7501, reported its status or
    /// withdrew it. Claude Code does this once the terminal says it understands the
    /// protocol, which SwiftTerm answers by itself.
    func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {
        onEvent(tab, .programStatusChanged(ProgramStatus(records)))
    }

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        let ranFor = shellStartedAt.map { ContinuousClock.now - $0 }

        onEvent(tab, .exited(code: exitCode, ranFor: ranFor))
    }
}
