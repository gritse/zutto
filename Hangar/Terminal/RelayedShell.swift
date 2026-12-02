//
//  RelayedShell.swift
//  Hangar
//

import Foundation
import SwiftTerm

/// The shell of a tab behind the relay, on the side with the window. The shell itself,
/// its pty and the headless terminal its output goes through are the session side, which
/// this only tells things and listens to (`ShellRelaying`). This stands between that
/// side and the tab's terminal view:
///
/// - What the view sends, typing and its own answers alike, is written to the session.
/// - The session is told the view's size when the shell starts and whenever it changes,
///   and its colors every time the view is styled.
/// - What comes out of the session is fed to the view, in order, and the session is
///   given back what the view has shown.
/// - What the terminal learns from the output, a title, the status of a program and
///   whether a full-screen program has the terminal, is told by the session, which
///   reads the output first, and not by the view.
///
/// The view is told nothing about the shell, and the session nothing about the view.
/// So the shell does not need the view: without one it runs on, and the session keeps
/// what it prints. How the view is wired to the session is in `RelayedShell+View.swift`.
///
/// Only this holds the session. The view and the task that reads the session's outputs
/// do not, so that a view that lives on after its tab, as the last one that had the
/// keyboard does, keeps neither the session nor its shell.
final class RelayedShell: TabShell {
    var onTitle: (String) -> Void = { _ in }
    var onProgramStatus: ([TerminalProgramStatus]) -> Void = { _ in }
    var onExit: (Int32?) -> Void = { _ in }

    /// The tab's terminal view, or `nil` while the tab has none. Only the code that
    /// wires a view, in `RelayedShell+View.swift`, sets it.
    var terminal: RelayedTerminalView?

    let session: any ShellRelaying

    private var whenPrinted: (@MainActor @Sendable () -> Void)?

    /// Whether the tab is still there to report to.
    private var isReporting = true

    /// The size the session was last told, so it is told only of a change. Set where
    /// the session is told, in `RelayedShell+View.swift`.
    var toldSize: TerminalSize?

    /// What programs report about themselves, as the session last told it.
    private var programStatus: [TerminalProgramStatus] = []

    /// Whether a full-screen program has the terminal, as the session last told it.
    private var isAlternateScreen = false

    /// - Parameter session: The session side. A test hands in a fake.
    init(terminal: RelayedTerminalView, session: any ShellRelaying = RelaySession()) {
        self.terminal = terminal
        self.session = session

        wire(terminal)

        // The session has a size from the start, so that a shell that starts while the
        // tab has no view does not start on a pty without one.
        windowResized()

        // The task ends when the session's outputs do: when the tab is closed, or when
        // nothing holds the session any more.
        Task { [weak self, weak session, outputs = session.outputs] in
            for await output in outputs {
                // What the view was to show counts as shown also when nobody is left
                // to show it, so that a shell that still prints is not held back.
                if case .shellPrinted(_, let read) = output {
                    session?.giveBack(read)
                }

                self?.deliver(output)
            }
        }
    }

    var isRunning: Bool {
        session.isRunning
    }

    var processes: ShellProcesses? {
        session.processes
    }

    var isShowingAlternateScreen: Bool {
        isAlternateScreen
    }

    var hasProgramStatus: Bool {
        !programStatus.isEmpty
    }

    func start(executable: String, environment: [String], name: String, directory: String) {
        // The session learns the window's size and colors before the shell prints anything.
        windowResized()
        windowRestyled()

        session.start(executable: executable, environment: environment, name: name, directory: directory)
    }

    func whenShellPrints(_ handler: (@MainActor @Sendable () -> Void)?) {
        whenPrinted = handler
    }

    /// The text takes the way of what is typed in the view, so the view's terminal
    /// knows of it as it knows of a key: it ends in `onInput`, and so at the session.
    /// Without a view it is written to the session as it is.
    func type(_ text: String) {
        guard let terminal else {
            session.write(Array(text.utf8)[...])
            return
        }

        terminal.send(txt: text)
    }

    /// The text goes through the session like the shell's output, so the headless
    /// terminal shows what the view shows, and in the same order.
    func show(_ text: String) {
        session.show(Array(text.utf8))
    }

    /// The headless terminal drops it first, and the view when the session hands that
    /// on, after everything the shell printed before.
    func clearProgramStatus() {
        session.clearProgramStatus()
    }

    func stopReporting() {
        isReporting = false
        whenPrinted = nil

        // The view may live a little longer than the tab, as the last one that had the
        // keyboard does. It must not write to the shell any more, nor hold the session.
        if let terminal {
            unwire(terminal, keepingInput: false)
        }
    }

    /// The shell is ended first, and only then does the window let go of the session.
    func terminate() {
        session.terminate()
        session.close()
    }

    // MARK: From the session

    private func deliver(_ output: RelayOutput) {
        guard isReporting else {
            return
        }

        switch output {
        case .shellPrinted(let bytes, _):
            feed(bytes)
            whenPrinted?()

        case .appPrinted(let bytes):
            feed(bytes)

        case .programStatusCleared:
            terminal?.clearProgramStatus()

        case .shellFailedToStart(let reason):
            // The terminal says so, as SwiftTerm's own view does.
            let message = String(localized: "The shell could not be started: \(reason)")

            show("\r\n\(message)\r\n")

        case .shellExited(let code):
            // What SwiftTerm's own view does when its shell ends: what only a running
            // program keeps up is dropped.
            terminal?.programStatusProcessExited()
            terminal?.resetMousePointerShapes()
            terminal?.endProgressReport()

            onExit(code)

        case .titleChanged(let title):
            onTitle(title)

        case .programStatusChanged(let records):
            programStatus = records
            onProgramStatus(records)

        case .alternateScreenChanged(let isAlternate):
            isAlternateScreen = isAlternate

        // Nobody asks the session for either yet.
        case .painted, .detached:
            break
        }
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
