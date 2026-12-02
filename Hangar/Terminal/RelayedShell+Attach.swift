//
//  RelayedShell+Attach.swift
//  Hangar
//

import os
import SwiftTerm

// Taking the view of a relayed tab's shell away, and attaching a fresh one.
//
// A view goes, and a fresh one takes over, at a place in the session's outputs, and not
// when the person asks: the session marks the place, after everything that was for the
// view before. So the view that goes has shown all of its output, and the paint the
// fresh one reads covers exactly that.

extension RelayedShell {
    private static let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Terminal")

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
}
