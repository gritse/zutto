//
//  PointerAfterDrag.swift
//  Zutto
//

import AppKit

/// Has a terminal really set its pointer again after a drag that was over it.
///
/// A few milliseconds after a drag ends macOS shows the arrow, also when the terminal has
/// set its I-beam in between. The app still takes the I-beam for its current pointer
/// then, and SwiftTerm sets no pointer that is current already: the arrow stayed until the
/// pointer left the terminal and came back. When the arrow comes the app is not told, so
/// nothing done at the drag's end is sure to be the last. In its place, each time the
/// terminal is asked for its pointer the arrow is made the current one first, up to the
/// first time that is surely later than macOS's.
///
/// It relies on SwiftTerm asking for the pointer (`pointerCursor(modifiers:)`) before it
/// looks at which one is current (`setPointer(at:modifiers:)` in `MacTerminalView.swift`):
/// look there again when SwiftTerm is taken at another version.
struct PointerAfterDrag {
    /// Longer than macOS takes to show the arrow, which was 4 to 14 ms.
    static let settling = Duration.milliseconds(500)

    private var ended: ContinuousClock.Instant?

    mutating func dragEnded(at now: ContinuousClock.Instant = .now) {
        ended = now
    }

    /// The terminal is asked for its pointer, which it sets if it is not the current one.
    ///
    /// SwiftTerm also asks while the pointer is somewhere else, when a key or the shell
    /// changes something the pointer depends on. Then the pointer is another view's and is
    /// left alone, and the drag's end is kept for when it is over this one.
    mutating func pointerAsked(by terminal: NSView, at now: ContinuousClock.Instant = .now) {
        guard let ended, terminal.isUnderPointer else {
            return
        }

        NSCursor.arrow.set()

        if ended.duration(to: now) > Self.settling {
            self.ended = nil
        }
    }
}

private extension NSView {
    /// Whether the pointer is over what shows of the view in its window.
    var isUnderPointer: Bool {
        guard let window else {
            return false
        }

        // A view that does not clip says that more than itself is visible.
        let shown = visibleRect.intersection(bounds)

        return shown.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
    }
}
