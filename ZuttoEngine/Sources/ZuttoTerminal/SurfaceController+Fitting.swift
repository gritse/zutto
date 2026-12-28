//
//  SurfaceController+Fitting.swift
//  ZuttoTerminal
//

#if os(iOS)

internal import UIKit

// Where a terminal's view goes in its surface, and when it is given its size.
//
// A view's size is its terminal's grid, and its session is told each grid it takes.
// So the surface alone sets a view's frame, and only once its own layout stood
// still: a turn, the keyboard and the bars of a screen that leaves move the surface
// through many sizes, and a terminal that followed them would be rewrapped and cut
// each time, with a program behind it that hears of none of it and draws nothing
// again. Until then the view keeps the frame it has, clipped by the surface.

extension SurfaceController {
    /// How long the surface's layout has to stand still before its views are given
    /// their size.
    static let sizeSettle = Duration.milliseconds(120)

    /// How long a layout that never stands still is waited for at most, as one that
    /// a screen's own animation keeps moving: then the views take the size there is,
    /// and the next after as long again.
    static let sizeSettleLimit = Duration.milliseconds(600)

    /// How long a turn is waited for at most. UIKit says when it is over; one whose
    /// end never comes must not keep a terminal from its size for good.
    static let turnLimit = Duration.seconds(2)

    /// How long a keyboard the engine gave the terminal is waited for at most.
    /// UIKit says when one is shown; one that never is, as there may be none with
    /// a keyboard of keys, must not keep a terminal from its size for good.
    static let keyboardLimit = Duration.seconds(1)

    /// Whether the surface gives its views no size for now: the screen goes away,
    /// and the bars that move with it must not resize a program; or the phone is
    /// turned, which is one change and not each size on the way; or the keyboard
    /// is on its way to the terminal by the engine's own hand, and the surface is
    /// as high as without it for a moment; or the person pinches the terminal. A
    /// turn ends when UIKit says so, when the surface did appear, or after
    /// `turnLimit`; the way out ends when the surface is gone or did appear again;
    /// the keyboard's way when UIKit says that one is shown, or after
    /// `keyboardLimit`; a pinch when the fingers are lifted.
    var holdsSizes: Bool {
        isLeaving || isTurning || awaitsKeyboard || pinch != nil
    }

    /// The size a fresh view is made in, and its session told before the paint: the
    /// one the surface had when its layout last stood still, which the views in it
    /// have too. So an attach that begins while the phone is turned or the screen
    /// goes away tells no size of the way. A surface that never stood still yet, as
    /// one that came into sight this moment, says the size it has.
    var sizeForAFreshView: CGSize {
        stillSize ?? viewIfLoaded?.bounds.size ?? .zero
    }

    /// The surface was laid out, or gives sizes again: once the layout stood still
    /// in another size, that is the surface's, and each view takes it. Meanwhile a
    /// view only moves, so that its last rows stay in sight.
    func layoutMoved() {
        hosted.forEach(keepInSight)

        guard let bounds = viewIfLoaded?.bounds.size else {
            return
        }

        // Back where it stood, with every view in its size: nothing moved.
        guard bounds != stillSize || hosted.contains(where: needsFitting) else {
            stopSettling()

            return
        }

        // A hold ends what moved before it: afterwards the layout has to stand still
        // anew, and is not taken at once for having moved long enough before.
        guard !holdsSizes else {
            stopSettling()

            return
        }

        let now = ContinuousClock.now
        let since = movingSince ?? now
        let left = now.duration(to: since + Self.sizeSettleLimit)

        movingSince = since
        settling?.cancel()
        settling = Task { [weak self] in
            guard (try? await Task.sleep(for: min(Self.sizeSettle, max(left, .zero)))) != nil else {
                return
            }

            self?.settle()
        }
    }

    /// The layout stood still, or moved for long enough: the size there is now is
    /// the surface's, and each view takes it.
    private func settle() {
        stopSettling()

        guard !holdsSizes, let bounds = viewIfLoaded?.bounds.size else {
            return
        }

        stillSize = bounds
        hosted.forEach(fit)
    }

    private func stopSettling() {
        settling?.cancel()
        settling = nil
        movingSince = nil
    }

    /// Lays a terminal's view out in the surface as it last stood still: in the
    /// whole rows it holds, from its top, with the surface's background below them.
    /// So a height that changes by less than a row changes nothing in the view,
    /// which would otherwise keep its rows where they stood and cut the one with the
    /// cursor.
    ///
    /// The library gives the view's terminal the grid of that size, and the view
    /// tells its session, in this turn. A surface that holds less than one row or
    /// two columns leaves the view as it is: its terminal keeps its grid and what is
    /// on it, and the session the size it has.
    func fit(_ terminal: PhoneTerminalView) {
        guard let frame = frame(for: terminal) else {
            keepInSight(terminal)

            return
        }

        guard terminal.frame != frame else {
            return
        }

        // In a lower frame the library cuts the rows below the cursor first, so a
        // program that has the whole screen shows its input box two rows off until it
        // has drawn again, which is as long as its answer takes. That is left as it
        // is: a picture of the old rows kept over the terminal meanwhile would be a
        // second state, and one that could hide a terminal that works.
        terminal.frame = frame

        // The library takes the grid of its bounds when it is laid out: now, so that
        // the session hears of it in this turn, and not whenever UIKit gets to it.
        terminal.layoutIfNeeded()
    }

    /// Whether a view would get another frame than it has.
    private func needsFitting(_ terminal: PhoneTerminalView) -> Bool {
        guard let frame = frame(for: terminal) else {
            return false
        }

        return terminal.frame != frame
    }

    /// Moves a view that keeps its size for now, without changing that size: its
    /// end stays at the surface's end while the surface is lower than it, as when
    /// the keyboard comes, so that the row with the cursor stays in sight and
    /// nothing jumps twice; in a surface that is higher it stays at the top, and the
    /// room below it is background until it is given its size.
    private func keepInSight(_ terminal: PhoneTerminalView) {
        guard let bounds = viewIfLoaded?.bounds else {
            return
        }

        let origin = CGPoint(x: 0, y: min(0, bounds.height - terminal.frame.height))

        if terminal.frame.origin != origin {
            terminal.frame.origin = origin
        }
    }

    /// Where a terminal's view goes in the surface as it last stood still, or `nil`
    /// while that holds less than one row or two columns of it.
    private func frame(for terminal: PhoneTerminalView) -> CGRect? {
        let bounds = CGRect(origin: .zero, size: sizeForAFreshView)

        let cell = terminal.cellSize

        guard cell.width > 0, cell.height > 0, bounds.width + 0.001 >= 2 * cell.width else {
            return nil
        }

        let rows = ((bounds.height + 0.001) / cell.height).rounded(.down)

        guard rows >= 1 else {
            return nil
        }

        // A pixel more than the rows need, so that the library counts as many.
        let scale = max(traitCollection.displayScale, 1)
        let height = min(((rows * cell.height * scale).rounded(.down) + 1) / scale, bounds.height)

        return CGRect(x: 0, y: 0, width: bounds.width, height: height)
    }
}

#endif
