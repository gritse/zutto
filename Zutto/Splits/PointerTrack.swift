//
//  PointerTrack.swift
//  Zutto
//

import CoreGraphics

/// Where the pointer was last seen over a pane, to tell a move from an event that says
/// the same place again: the pointer focuses a pane only when it moves over it, as
/// Ghostty's `mouseMoved` has it.
nonisolated struct PointerTrack: Equatable, Sendable {
    private var last: CGPoint?

    /// Notes where the pointer is, and whether that is a move from where it was seen
    /// last.
    mutating func moved(to location: CGPoint) -> Bool {
        defer {
            last = location
        }

        return location != last
    }
}
