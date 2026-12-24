//
//  SessionShell+Attach.swift
//  Zutto
//

import os
import SwiftTerm
import ZuttoProtocol

// Taking the view of a relayed tab's shell away, and attaching a fresh one.
//
// A view goes, and a fresh one takes over, at a place in the session's outputs, and not
// when the person asks: the session marks the place, after everything that was for the
// view before. So the view that goes has shown all of its output, and the paint the
// fresh one reads covers exactly that.
//
// Every attach asks the session for a paint of its own, and the view takes over with
// the paint of the attach that was asked for last. So what was asked in between, in the
// order it was asked, holds in the end: after Reattach, Detach and Reattach the tab has
// a view, because the paint of the second Reattach comes after the place where the
// Detach took the view away. And the colors a fresh view told the session are in the
// paint it reads, because its own attach was asked for after them.

private let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Terminal")

extension SessionShell {
    /// Has a fresh view show the tab from where the session paints it. Until then the
    /// view the tab has, if any, goes on showing it.
    ///
    /// - Parameter fresh: A view that is styled already, was fed nothing, and was not
    ///   laid out: it takes its own size once it is put on screen, after the paint
    ///   gave it the session's (`SessionTerminal.onResize`). One that was laid out
    ///   is the app's to see to, before this and after the paint
    ///   (`SessionTerminal.terminalSize`).
    public func attach(_ fresh: View) {
        guard isReporting else {
            return
        }

        // A session that is gone paints nothing. A tab without a view gets this one,
        // to say so in. One that has a view keeps it, with what it shows.
        guard loss == nil else {
            if terminal == nil {
                showLoss(in: fresh)
            }

            return
        }

        // The window's colors may be other ones than the session knows, after a theme
        // changed while the tab had no view. Colors it knows are not told again:
        // telling them takes back what a program set, which the paint is to carry.
        //
        // A shell that never told its colors found its session again after a launch,
        // and does not know what the session was styled with. It tells its colors and
        // leaves it to the session to take them only if they are other ones.
        if let colors = fresh.windowColors, colors != toldColors {
            let knowsNothing = toldColors == nil

            toldColors = colors
            session.restyle(colors, ifChanged: knowsNothing)
        }

        session.attach()
        awaitedPaints += 1
        waiting = fresh
    }

    /// Leaves the tab without a view, from where the session says. Until then the view
    /// goes on showing the tab.
    public func detach() {
        guard isReporting else {
            return
        }

        session.detach()
    }

    /// The session painted: the view that waits reads the paint and takes over, when
    /// this is the paint of the attach that was asked for last. An earlier paint is
    /// left unread: the one that counts is still to come.
    func attachWaitingView(reading paint: RelayPaint) {
        awaitedPaints = max(awaitedPaints - 1, 0)

        guard awaitedPaints == 0, let fresh = waiting else {
            return
        }

        waiting = nil

        // First: the old view is off the screen before the fresh one reads anything.
        // It says nothing about losing the keyboard, because a view that was closed
        // sends nothing. The fresh view's terminal says where the focus is: when the
        // paint turns focus reports on, and when the view gets the keyboard.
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

        // The theme may have changed after the attach was asked for, while the view
        // waited for its paint: it told nobody then. The session hears of it now, and
        // after it a program that asked to be told of other colors, which the paint
        // carried over.
        if let colors = fresh.windowColors, colors != toldColors {
            windowRestyled()
            fresh.notifyColorScheme()
        }

        // What the session told as it changed, as it is now: the same, for a window
        // that was there all along. Nothing is reported for it.
        programStatus = paint.programStatus
        isAlternateScreen = paint.isShowingAlternateScreen

        // The fresh view says its size once it is laid out, whatever it is.
        toldSize = nil

        logComparison(of: fresh, with: paint, readIn: took)
        onAttach(paint.title, ProgramStatus(paint.programStatus))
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
    ///
    /// SwiftTerm's view hands on what its terminal sends a turn of the main queue after
    /// it was fed, and only if the view is still there by then
    /// (`AppleTerminalView.swift` 2139–2155 at `6d86d9f`). So the view is kept for that
    /// turn, wired to the shell, and then cut off from it for good.
    private func letGo(of view: View) {
        unwire(view, keepingInput: true)
        onLetGo(view)

        Task {
            await Task.yield()

            view.onInput = { _ in }
        }
    }

    /// Says in the log how long the view took to read a paint: it reads on the main
    /// actor, where nothing else happens meanwhile. When the settings ask for it, it
    /// also says whether the view ended up where the headless terminal was, which
    /// nothing on screen tells. That is asked for and not always done: the view's
    /// whole scrollback is written out for it, on the main actor, at every attach.
    private func logComparison(of view: View, with paint: RelayPaint, readIn took: Duration) {
        let bytes = paint.steps.reduce(0) { $0 + $1.bytes.count }
        let milliseconds = Int(took / .milliseconds(1))

        guard comparesRepaints, let fingerprint = view.fingerprint else {
            logger.notice("The repaint was read (\(bytes) bytes, in \(milliseconds) ms)")

            return
        }

        // A session with another build of SwiftTerm sends no fingerprint: its numbers
        // are not made as this view's are.
        guard let painted = paint.fingerprint else {
            logger.notice(
                "The repaint was not compared with the headless terminal (\(bytes) bytes, read in \(milliseconds) ms)"
            )
            return
        }

        let differences = fingerprint.differences(from: painted).filter { !paint.uncompared.contains($0) }

        guard !differences.isEmpty else {
            logger.notice("The repaint matches the headless terminal (\(bytes) bytes, read in \(milliseconds) ms)")
            return
        }

        let parts = differences.map(\.name).joined(separator: ", ")

        logger.notice(
            "The repaint differs from the headless terminal in \(parts, privacy: .public) (\(bytes) bytes, read in \(milliseconds) ms)"
        )
    }
}
