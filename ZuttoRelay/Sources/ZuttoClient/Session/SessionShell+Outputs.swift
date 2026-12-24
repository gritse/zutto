//
//  SessionShell+Outputs.swift
//  Zutto
//

import Foundation
import SwiftTerm
import ZuttoProtocol

// What comes out of the session, each in the order it happened, and what is done with it.

extension SessionShell {
    /// Takes one output of the session. A tab that is gone takes none.
    func deliver(_ output: RelayOutput) {
        guard isReporting else {
            return
        }

        switch output {
        case .shellPrinted(let bytes, _):
            feed(bytes)
            whenPrinted?()

        case .appPrinted(let bytes):
            feed(bytes)

        // The session answers `processes` from what it holds, or from the last of
        // these it got: nothing is kept here.
        case .processesChanged, .windowConnected:
            break

        case .shellFailedToStart(let reason):
            // The terminal says so, as SwiftTerm's own view does.
            show("\r\n\(wording.shellNotStarted(reason))\r\n")

        case .shellExited(let code):
            dropWhatAProgramKeptUp()
            onExit(code)

        case .titleChanged(let title):
            onTitle(title)

        case .programStatusChanged(let records):
            programStatus = records
            onProgramStatus(ProgramStatus(records))

        case .alternateScreenChanged(let isAlternate):
            isAlternateScreen = isAlternate

        // For a session's watchers: no window is told it, and one that were would
        // have nothing to do, as the folder comes from the agent.
        case .directoryReported:
            break

        case .painted(let paint):
            attachWaitingView(reading: paint)

        case .detached:
            dropView()
        }
    }

    /// What SwiftTerm's own view does when its shell ends: what only a running program
    /// keeps up in the view is dropped, its status, the pointer it chose and its
    /// progress. It is done when the shell ended, and when the session went away with it.
    func dropWhatAProgramKeptUp() {
        terminal?.programStatusProcessExited()
        terminal?.resetMousePointerShapes()
        terminal?.endProgressReport()
    }

    /// Shows bytes in the view. A tab without a view shows nothing: the session keeps
    /// what was printed, for the view that comes next.
    private func feed(_ bytes: [UInt8]) {
        guard let terminal, !bytes.isEmpty else {
            return
        }

        terminal.feed(byteArray: bytes[...])
    }
}
