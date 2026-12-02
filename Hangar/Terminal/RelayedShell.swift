//
//  RelayedShell.swift
//  Hangar
//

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
///
/// The view is told nothing about the shell, and the session nothing about the view.
final class RelayedShell: TabShell {
    var onTitle: (String) -> Void = { _ in }
    var onProgramStatus: ([TerminalProgramStatus]) -> Void = { _ in }
    var onExit: (Int32?) -> Void = { _ in }

    private let terminal: RelayedTerminalView
    private let session: any ShellRelaying

    private var whenPrinted: (@MainActor @Sendable () -> Void)?

    /// Whether the tab is still there to report to.
    private var isReporting = true

    /// The size the session was last told, so it is told only of a change.
    private var toldSize: TerminalSize?

    /// - Parameter session: The session side. A test hands in a fake.
    init(terminal: RelayedTerminalView, session: any ShellRelaying = RelaySession()) {
        self.terminal = terminal
        self.session = session

        terminal.onInput = { bytes in
            session.write(bytes)
        }

        terminal.onResize = { [weak self] in
            self?.windowResized()
        }

        terminal.onRestyle = { [weak self] in
            self?.windowRestyled()
        }

        terminal.onTitle = { [weak self] title in
            self?.onTitle(title)
        }

        terminal.onProgramStatus = { [weak self] records in
            self?.onProgramStatus(records)
        }

        // The task ends when the session's outputs do: when the tab is closed, or when
        // nothing holds the session any more.
        Task { [weak self, outputs = session.outputs] in
            for await output in outputs {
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
        terminal.terminalInputStateSnapshot()?.isAlternateBuffer != false
    }

    var hasProgramStatus: Bool {
        !terminal.programStatusRecords.isEmpty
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

    func type(_ text: String) {
        session.write(Array(text.utf8)[...])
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
        terminal.onInput = { _ in }
        terminal.onResize = {}
        terminal.onRestyle = {}
        terminal.onTitle = { _ in }
        terminal.onProgramStatus = { _ in }

        session.close()
    }

    func terminate() {
        session.terminate()
    }

    // MARK: From the session

    private func deliver(_ output: RelayOutput) {
        // What the view was to show counts as shown also when the tab is gone, so that
        // a shell that still prints is not held back by it.
        if case .shellPrinted(_, let read) = output {
            session.giveBack(read)
        }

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
            terminal.clearProgramStatus()

        case .shellExited(let code):
            // What SwiftTerm's own view does when its shell ends: what only a running
            // program keeps up is dropped.
            terminal.programStatusProcessExited()
            terminal.resetMousePointerShapes()
            terminal.endProgressReport()

            onExit(code)
        }
    }

    private func feed(_ bytes: [UInt8]) {
        guard !bytes.isEmpty else {
            return
        }

        terminal.feed(byteArray: bytes[...])
    }

    // MARK: To the session

    /// Tells the session the size the view's terminal has now, if it is another one
    /// than it was told.
    private func windowResized() {
        let size = terminal.terminalSize

        guard size != toldSize else {
            return
        }

        toldSize = size
        session.resize(to: size)
    }

    /// Tells the session the colors the view was styled with. It is told every time,
    /// because styling takes back whatever a program had set.
    private func windowRestyled() {
        guard let colors = terminal.windowColors else {
            return
        }

        session.restyle(colors)
    }
}
