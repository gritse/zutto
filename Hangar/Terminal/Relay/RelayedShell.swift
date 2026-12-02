//
//  RelayedShell.swift
//  Hangar
//

import Darwin
import Foundation
import SwiftTerm

/// The shell of a tab behind the relay. The shell runs on a pty that this holds, not
/// the view. What it prints goes to the relay, which reads it with a headless terminal
/// off the main actor and hands the view what is left to show. What the view sends,
/// typing and its own answers alike, goes to the pty.
///
/// ```
/// shell ──► pty ──► inbox ──► relay (headless terminal) ──► view
///   ▲                              │ answers                  │ typing, answers
///   └──────────────────────────────┴──────────────────────────┘
/// ```
///
/// The view is told nothing about the shell. The relay is told what the window knows:
/// its size, its colors and the size of its cells, when the shell starts and whenever
/// they change.
final class RelayedShell: TabShell {
    var onTitle: (String) -> Void = { _ in }
    var onProgramStatus: ([TerminalProgramStatus]) -> Void = { _ in }
    var onExit: (Int32?) -> Void = { _ in }

    private let terminal: RelayedTerminalView
    private let inbox = RelayInbox()
    private let pipe: ShellPipe

    /// The shell's process and its pty. They are held here, so the app can still ask
    /// the system what runs on the pty.
    private let pty: ShellPty

    /// Runs the relay for as long as the tab is open.
    private var relaying: Task<Void, Never>?

    private var whenPrinted: (@MainActor @Sendable () -> Void)?

    /// How long SwiftTerm goes on reading what a shell that ended has left in its pty,
    /// in seconds. Its own half a second is not enough here: the thread that reads may
    /// be waiting at the inbox for the window to catch up, and what is not read in time
    /// is dropped. The shell is reported as ended once all is read, or after this long.
    private static let drainTimeout: TimeInterval = 5

    /// Whether the tab is still there to report to.
    private var isReporting = true

    /// What the relay was last told the window knows, so it is told only of a change.
    private var toldFacts: WindowFacts?

    init(terminal: RelayedTerminalView) {
        self.terminal = terminal

        pipe = ShellPipe(inbox: inbox)

        // The output is handed over on the thread that reads the pty, where the inbox
        // may make it wait.
        let process = LocalProcess(delegate: pipe, directDelivery: true)

        process.drainTimeout = Self.drainTimeout

        let pty = ShellPty(process: process)
        let relay = TerminalRelay()

        self.pty = pty

        terminal.onInput = { bytes in
            pty.write(bytes)
        }

        terminal.onResize = { [weak self] in
            self?.windowResized()
        }

        terminal.onRestyle = { [weak self] in
            self?.windowChanged()
        }

        terminal.onTitle = { [weak self] title in
            self?.onTitle(title)
        }

        terminal.onProgramStatus = { [weak self] records in
            self?.onProgramStatus(records)
        }

        relaying = Task { [weak self, inbox] in
            await relay.run(inbox) { answers in
                pty.write(answers[...])
            } show: { [weak self] output in
                self?.deliver(output)
            }
        }
    }

    deinit {
        // Ends the relay's task, should the tab go without `stopReporting`.
        inbox.close()
    }

    var isRunning: Bool {
        pty.isRunning
    }

    var processes: ShellProcesses? {
        pty.processes
    }

    var isShowingAlternateScreen: Bool {
        terminal.terminalInputStateSnapshot()?.isAlternateBuffer != false
    }

    var hasProgramStatus: Bool {
        !terminal.programStatusRecords.isEmpty
    }

    func start(executable: String, environment: [String], name: String, directory: String) {
        // The relay learns the window's size before the shell prints anything.
        windowResized()

        pty.process.startProcess(
            executable: executable,
            environment: environment,
            execName: name,
            currentDirectory: directory
        )
    }

    func whenShellPrints(_ handler: (@MainActor @Sendable () -> Void)?) {
        whenPrinted = handler
    }

    func type(_ text: String) {
        pty.write(Array(text.utf8)[...])
    }

    /// The text goes through the relay like the shell's output, so the headless
    /// terminal shows what the view shows, and in the same order.
    func show(_ text: String) {
        inbox.put(.appPrinted(Array(text.utf8)))
    }

    func clearProgramStatus() {
        terminal.clearProgramStatus()
        inbox.put(.programStatusCleared)
    }

    func stopReporting() {
        isReporting = false
        whenPrinted = nil

        terminal.onResize = {}
        terminal.onRestyle = {}
        terminal.onTitle = { _ in }
        terminal.onProgramStatus = { _ in }

        inbox.close()
        relaying?.cancel()
    }

    func terminate() {
        pty.end()
    }

    // MARK: From the relay

    private func deliver(_ output: RelayOutput) {
        guard isReporting else {
            return
        }

        switch output {
        case .shellPrinted(let bytes):
            feed(bytes)
            whenPrinted?()

        case .appPrinted(let bytes):
            feed(bytes)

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

    // MARK: To the relay

    /// Tells the pty and the relay the size the view's terminal has now, in cells and
    /// in pixels.
    private func windowResized() {
        let cells = terminal.terminalDimensions

        windowChanged()

        let size = winsize(
            ws_row: UInt16(clamping: cells.rows),
            ws_col: UInt16(clamping: cells.cols),
            ws_xpixel: UInt16(clamping: cells.cols * (toldFacts?.cellWidth ?? 0)),
            ws_ypixel: UInt16(clamping: cells.rows * (toldFacts?.cellHeight ?? 0))
        )

        let old = pipe.windowSize

        guard size.ws_row != old.ws_row || size.ws_col != old.ws_col
            || size.ws_xpixel != old.ws_xpixel || size.ws_ypixel != old.ws_ypixel
        else {
            return
        }

        pipe.windowSize = size
        inbox.put(.windowResized(cols: cells.cols, rows: cells.rows))

        // Nothing happens while the shell has not started: it gets the size then.
        pty.resize(to: size)
    }

    /// Tells the relay what the window knows, if that changed.
    private func windowChanged() {
        guard let facts = terminal.windowFacts, facts != toldFacts else {
            return
        }

        toldFacts = facts
        inbox.put(.windowChanged(facts))
    }
}
