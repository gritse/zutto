//
//  RelayedShell.swift
//  Hangar
//

import Foundation
import SwiftTerm
import HangarRelay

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
/// what it prints. A view can be taken away, and a fresh one attached, which the
/// session paints: that is in `RelayedShell+Attach.swift`, and how a view is wired in
/// `RelayedShell+View.swift`. What is done with each output of the session is in
/// `RelayedShell+Outputs.swift`, and what happens when the session is gone in
/// `RelayedShell+Loss.swift`. What those files read and set here is not private for
/// that reason alone.
///
/// Only this holds the session. The view and the task that reads the session's outputs
/// do not, so that a view that lives on after its tab, as the last one that had the
/// keyboard does, keeps neither the session nor its shell.
final class RelayedShell: TabShell {
    var onTitle: (String) -> Void = { _ in }
    var onProgramStatus: (ProgramStatus?) -> Void = { _ in }
    var onExit: (Int32?) -> Void = { _ in }

    /// Called with a view the tab no longer shows, for whoever put it on screen to
    /// take it off. What the view still sends reaches the session.
    var onLetGo: (RelayedTerminalView) -> Void = { _ in }

    /// Called when a fresh view was painted and took over: `terminal` is that view.
    /// It is called with the title and the status of the program as the paint has
    /// them, which is how a tab that found its session again learns them. A view
    /// that only says that the session is gone comes with neither.
    var onAttach: (String?, ProgramStatus?) -> Void = { _, _ in }

    /// Called when the tab has no view any more: `terminal` is `nil`.
    var onDetach: () -> Void = {}

    /// Called when the session is gone without the window having let go of it, with
    /// why, after the tab's view has said so, if the tab has one.
    var onLoss: (SessionLoss) -> Void = { _ in }

    /// The tab's terminal view, or `nil` while the tab has none.
    var terminal: RelayedTerminalView?

    /// A fresh view that waits for its paint: the last one that was to be attached.
    var waiting: RelayedTerminalView?

    /// How many paints the session was asked for and has not handed over. Each attach
    /// asks for its own, and the view that waits takes over with the last of them.
    var awaitedPaints = 0

    let session: any ShellRelaying

    var whenPrinted: (@MainActor @Sendable () -> Void)?

    /// Whether the tab is still there to report to.
    var isReporting = true

    /// The size the session was last told, so it is told only of a change.
    var toldSize: TerminalSize?

    /// The colors the session was last told, so that a fresh view tells them only when
    /// they are other ones.
    var toldColors: WindowColors?

    /// What programs report about themselves, as the session last told it.
    var programStatus: [RelayProgramStatus] = []

    /// Whether a full-screen program has the terminal, as the session last told it.
    var isAlternateScreen = false

    /// Why the session is gone, once it went without the window letting go of it.
    var loss: SessionLoss?

    /// Whether nothing reaches the session from the view, or from `type`, as the
    /// tab's connection is gone or may be (`TabRelayPhase.reconnecting`): a key is
    /// refused with a beep by the view (`TerminalKeyMonitor`), and what the view
    /// answers by itself, a focus report or an answer to a query, is dropped
    /// silently. For as long as the shell is the tab's: a tab that attaches again
    /// lets go of it.
    var refusesTyping = false {
        didSet {
            terminal?.refusesTyping = refusesTyping
        }
    }

    /// Whether a view that read a paint is compared with the session's headless
    /// terminal, for the log. It costs a pass over the view's whole scrollback.
    var comparesRepaints = false

    /// - Parameters:
    ///   - terminal: The tab's view, for a tab that opens now. A tab that finds its
    ///     session again after a launch has none yet: its first view is attached,
    ///     and painted by the session. Without a view nothing is wired, and the
    ///     session is told no size: it has the one its last window told it.
    ///   - session: The session side: for a tab a client that speaks the session
    ///     protocol to it, and in a test a fake.
    init(terminal: RelayedTerminalView?, session: any ShellRelaying) {
        self.terminal = terminal
        self.session = session

        if let terminal {
            wire(terminal)
        }

        // The session has a size from the start, so that a shell that starts while the
        // tab has no view does not start on a pty without one.
        windowResized()

        // The task ends when the session's outputs do: when the tab is closed, when
        // nothing holds the session any more, or when the session is gone.
        Task { [weak self, weak session, outputs = session.outputs] in
            for await output in outputs {
                // What the view was to show counts as shown also when nobody is left
                // to show it, so that a shell that still prints is not held back.
                if case .shellPrinted(_, let read) = output {
                    session?.giveBack(read)
                }

                self?.deliver(output)
            }

            self?.sessionWentAway()
        }
    }

    var isRunning: Bool {
        session.isRunning
    }

    var processes: ShellProcesses? {
        session.processes
    }

    var isOnThisMac: Bool {
        session.isOnThisMac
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

        session.start(ShellStart(executable: executable, environment: environment, name: name, directory: directory))
    }

    /// Starts the shell the session chooses, on the machine the session runs on: the
    /// account's own, as a login shell, in the home folder there. This is for a
    /// session on another machine, of which the window knows neither the shell nor
    /// the environment.
    ///
    /// - Parameter terminalEnvironment: What the window's terminal is to a program,
    ///   as `NAME=value` entries, which the session cannot know.
    func startOnHost(terminalEnvironment: [String]) {
        windowResized()
        windowRestyled()

        session.start(ShellStart(terminalEnvironment: terminalEnvironment))
    }

    func whenShellPrints(_ handler: (@MainActor @Sendable () -> Void)?) {
        whenPrinted = handler
    }

    /// The text takes the way of what is typed in the view, so the view's terminal
    /// knows of it as it knows of a key: it ends in `onInput`, and so at the session.
    /// Without a view it is written to the session as it is.
    func type(_ text: String) {
        guard !refusesTyping else {
            return
        }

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

    /// The headless terminal drops it, after everything the shell printed before, and
    /// the session then tells that no program reports a status any more.
    func clearProgramStatus() {
        session.clearProgramStatus()
    }

    func stopReporting() {
        isReporting = false
        whenPrinted = nil
        waiting = nil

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

    /// The window lets go of the session, and the shell runs on.
    func letGo() {
        session.close()
    }
}
