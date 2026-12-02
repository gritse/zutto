//
//  TerminalSession+Reports.swift
//  Hangar
//

import SwiftTerm

// What the shell and the terminal tell, passed on as events. What an event means is
// decided by the tabs reducer, not here.

extension TerminalSession {
    /// Has the shell report to this session. Called once, when the session is created.
    func listenToShell() {
        shell.onTitle = { [weak self] title in
            self?.titleChanged(title)
        }

        shell.onProgramStatus = { [weak self] records in
            self?.programStatusChanged(records)
        }

        shell.onExit = { [weak self] code in
            self?.shellExited(code: code)
        }

        relayed?.onLetGo = { [weak self] view in
            self?.letGo(of: view)
        }

        relayed?.onAttach = { [weak self] in
            self?.viewAttached()
        }

        relayed?.onDetach = { [weak self] in
            self?.viewDetached()
        }
    }

    /// A fresh view shows the tab. The settings may have changed since it was made.
    private func viewAttached() {
        terminal?.config = config

        onEvent(tab, .attached)
    }

    private func viewDetached() {
        onEvent(tab, .detached)
    }

    private func titleChanged(_ title: String) {
        onEvent(tab, .titleChanged(title))
    }

    /// A program that speaks the status protocol, OSC 7501, reported its status or
    /// withdrew it. Claude Code does this once the terminal says it understands the
    /// protocol, which SwiftTerm answers by itself.
    private func programStatusChanged(_ records: [TerminalProgramStatus]) {
        onEvent(tab, .programStatusChanged(ProgramStatus(records)))
    }

    private func shellExited(code: Int32?) {
        let ranFor = shellStartedAt.map { ContinuousClock.now - $0 }

        onEvent(tab, .exited(code: code, ranFor: ranFor))
    }
}
