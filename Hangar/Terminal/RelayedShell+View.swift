//
//  RelayedShell+View.swift
//  Hangar
//

import os
import SwiftTerm

// The view of a relayed tab's shell: how it is wired to the session, how it is taken
// away and a fresh one attached, and what the session is told about it.
//
// A view goes, and a fresh one takes over, at a place in the session's outputs, and not
// when the person asks: the session marks the place, after everything that was for the
// view before. So the view that goes has shown all of its output, and the paint the
// fresh one reads covers exactly that.

extension RelayedShell {
    private static let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Terminal")

    // MARK: Taking the view away, and attaching a fresh one

    /// Has a fresh view show the tab from where the session paints it. Until then the
    /// view the tab has, if any, goes on showing it.
    ///
    /// - Parameter fresh: A view that is styled already, and was fed nothing.
    func attach(_ fresh: RelayedTerminalView) {
        guard isReporting else {
            return
        }

        // The window's colors may be other ones than the session knows, after a theme
        // changed while the tab had no view. Colors it knows are not told again:
        // telling them takes back what a program set, which the paint is to carry.
        if let colors = fresh.windowColors, colors != toldColors {
            toldColors = colors
            session.restyle(colors)
        }

        if waiting == nil {
            session.attach()
        }

        waiting = fresh
    }

    /// Leaves the tab without a view, from where the session says. Until then the view
    /// goes on showing the tab.
    func detach() {
        guard isReporting else {
            return
        }

        session.detach()
    }

    /// The session painted: the view that waits reads the paint and takes over.
    func attachWaitingView(reading paint: RelayPaint) {
        guard let fresh = waiting else {
            return
        }

        waiting = nil

        // First, so that what the old view sends when it loses the keyboard is on its
        // way before anything the fresh one sends.
        if let old = terminal {
            letGo(of: old)
        }

        let start = ContinuousClock.now

        // The size comes before the bytes: SwiftTerm's view resets its terminal when it
        // is given a size (`AppleTerminalView.swift` 5410 at `6d86d9f`).
        for step in paint.steps {
            fresh.resize(cols: step.cols, rows: step.rows)
            fresh.feed(byteArray: step.bytes[...])
        }

        let took = ContinuousClock.now - start

        wire(fresh)
        terminal = fresh

        // The fresh view says its size once it is laid out, whatever it is.
        toldSize = nil

        logComparison(of: fresh, with: paint, readIn: took)
        onAttach()
    }

    /// The session says that the tab has no view from here on.
    func dropView() {
        guard let old = terminal else {
            return
        }

        terminal = nil
        letGo(of: old)
        onDetach()
    }

    /// The view shows the tab no longer. Its last answers are still on their way.
    private func letGo(of view: RelayedTerminalView) {
        unwire(view, keepingInput: true)
        onLetGo(view)
    }

    /// Says in the log whether the view that read a paint ended up where the headless
    /// terminal was, which nothing on screen tells, and how long the view took to read
    /// the paint: it reads on the main actor, where nothing else happens meanwhile.
    private func logComparison(of view: RelayedTerminalView, with paint: RelayPaint, readIn took: Duration) {
        guard let fingerprint = view.fingerprint else {
            return
        }

        let bytes = paint.steps.reduce(0) { $0 + $1.bytes.count }
        let milliseconds = Int(took / .milliseconds(1))

        var differences = fingerprint.differences(from: paint.fingerprint)

        // The screen behind a full-screen program was painted at the size it had, and
        // the view has brought it to the terminal's since. The headless terminal does
        // that when the program leaves.
        if paint.steps.count > 1 {
            differences.removeAll { $0 == .screen }
        }

        guard !differences.isEmpty else {
            Self.logger.notice("The repaint matches the headless terminal (\(bytes) bytes, read in \(milliseconds) ms)")
            return
        }

        let parts = differences.map(\.rawValue).joined(separator: ", ")

        Self.logger.notice(
            "The repaint differs from the headless terminal in \(parts, privacy: .public) (\(bytes) bytes, read in \(milliseconds) ms)"
        )
    }

    // MARK: Wiring a view

    /// Has the view tell the session what it sends, and this when its size or its
    /// colors may be other ones.
    func wire(_ view: RelayedTerminalView) {
        view.onInput = { [weak session] bytes in
            session?.write(bytes)
        }

        view.onResize = { [weak self] in
            self?.windowResized()
        }

        view.onRestyle = { [weak self] in
            self?.windowRestyled()
        }
    }

    /// The view tells nothing about its size and its colors any more.
    ///
    /// - Parameter keepingInput: Whether what the view sends still reaches the session.
    ///   A view answers a hop to the main queue after it was fed
    ///   (`AppleTerminalView.swift` 2139–2155 at `6d86d9f`), so the one that was just
    ///   fed its last output has answers on their way.
    func unwire(_ view: RelayedTerminalView, keepingInput: Bool) {
        view.onResize = {}
        view.onRestyle = {}

        if !keepingInput {
            view.onInput = { _ in }
        }
    }

    // MARK: To the session

    /// Tells the session the size the view's terminal has now, if it is another one
    /// than it was told. Without a view the session keeps the size it has.
    func windowResized() {
        guard let size = terminal?.terminalSize, size != toldSize else {
            return
        }

        toldSize = size
        session.resize(to: size)
    }

    /// Tells the session the colors the view was styled with. It is told every time,
    /// because styling takes back whatever a program had set.
    func windowRestyled() {
        guard let colors = terminal?.windowColors else {
            return
        }

        toldColors = colors
        session.restyle(colors)
    }
}
