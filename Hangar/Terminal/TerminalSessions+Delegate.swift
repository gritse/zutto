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

    /// A program that speaks the status protocol, OSC 7501, reported its status or
    /// withdrew it. Claude Code does this once the terminal says it understands the
    /// protocol, which SwiftTerm answers by itself.
    func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {
        guard let tab = (source as? HangarTerminalView)?.tabID else {
            return
        }

        // The record without an id is the program itself. The others are tasks it started.
        let program = records.first { $0.id.isEmpty }

        onEvent(tab, .programChanged(program?.app))
    }

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        guard let terminal = source as? HangarTerminalView, let tab = terminal.tabID else {
            return
        }

        let ranFor = terminal.shellStartedAt.map { ContinuousClock.now - $0 }

        onEvent(tab, .exited(code: exitCode, ranFor: ranFor))
    }
}
