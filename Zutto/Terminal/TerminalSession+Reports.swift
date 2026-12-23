//
//  TerminalSession+Reports.swift
//  Zutto
//

import SwiftTerm

// What the shell and the terminal tell, passed on as events. What an event means is
// decided by the tabs reducer, not here.

extension TerminalSession {
    /// Has the shell report to this session. Called once, when the session is created.
    func listenToShell() {
        shell.onTitle = { [weak self] title in
            self?.titleSettle.take(title)
        }

        titleSettle.onSettled = { [weak self] title in
            self?.titleChanged(title)
        }

        shell.onProgramStatus = { [weak self] status in
            self?.programStatusChanged(status)
        }

        shell.onExit = { [weak self] code in
            self?.shellExited(code: code)
        }

        relayed?.onLetGo = { [weak self] view in
            self?.letGoAfterSwap(view)
        }

        relayed?.onAttach = { [weak self] title, status in
            self?.viewAttached(title: title, status: status)
        }

        relayed?.onDetach = { [weak self] in
            self?.viewDetached()
        }

        relayed?.onLoss = { [weak self] loss in
            self?.sessionLost(loss)
        }
    }

    private func sessionLost(_ loss: SessionLoss) {
        onEvent(tab, .sessionLost(loss))
    }

    /// A fresh view shows the tab. The settings may have changed since it was made.
    ///
    /// The tab may take its title from the paint, and may have had one from its agent
    /// while it was not connected, so what was passed on last is not gone by any more:
    /// the title that comes next is passed on whatever it is. One that waits is left
    /// waiting: it is what the paint says too, which a tab that was attached all along
    /// does not take.
    private func viewAttached(title: String?, status: ProgramStatus?) {
        terminal?.config = config
        titleSettle.forgetWhatWasPassedOn()

        onEvent(tab, .attached(title: title, status: status))
    }

    private func viewDetached() {
        onEvent(tab, .detached)
    }

    /// A title held for the settle (`TitleSettle`), and is not the one told last.
    private func titleChanged(_ title: String) {
        onEvent(tab, .titleChanged(title))
    }

    /// A program that speaks the status protocol, OSC 7501, reported its status or
    /// withdrew it. Claude Code does this once the terminal says it understands the
    /// protocol, which SwiftTerm answers by itself.
    private func programStatusChanged(_ status: ProgramStatus?) {
        onEvent(tab, .programStatusChanged(status))
    }

    /// A title the shell set as it ended, as that of its `exit`, is not passed on.
    private func shellExited(code: Int32?) {
        let ranFor = shellStartedAt.map { ContinuousClock.now - $0 }

        titleSettle.cancel()

        onEvent(tab, .exited(code: code, ranFor: ranFor))
    }
}
