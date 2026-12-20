//
//  PointerTrack.swift
//  Zutto
//

import CoreGraphics

/// Where the pointer was last seen over a pane, to tell a move from an event that says
/// a place once: the pointer focuses a pane only when it moves over it, as Ghostty's
/// `mouseMoved` has it. SwiftUI's hover says the pointer's place once when it comes
/// over a pane, also when the pane comes under a pointer that rests, as when a menu
/// closes or the layout changes, and only a second place, another than that one, is a
/// move.
nonisolated struct PointerTrack: Equatable, Sendable {
    private var last: CGPoint?

    /// Notes where the pointer is, and whether that is a move from where it was seen
    /// last over the pane.
    mutating func moved(to location: CGPoint) -> Bool {
        defer {
            last = location
        }

        guard let last else {
            return false
        }

        return location != last
    }

    /// The pointer left the pane: where it comes back is a place said once.
    mutating func left() {
        last = nil
    }
}
