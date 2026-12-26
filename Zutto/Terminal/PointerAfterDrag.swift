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
struct PointerAfterDrag {
    /// Longer than macOS takes to show the arrow, which was 4 to 14 ms.
    static let settling = Duration.milliseconds(500)

    private var ended: ContinuousClock.Instant?

    mutating func dragEnded(at now: ContinuousClock.Instant = .now) {
        ended = now
    }

    /// The terminal is asked for its pointer, which it sets if it is not the current one.
    mutating func pointerAsked(at now: ContinuousClock.Instant = .now) {
        guard let ended else {
            return
        }

        NSCursor.arrow.set()

        if ended.duration(to: now) > Self.settling {
            self.ended = nil
        }
    }
}
