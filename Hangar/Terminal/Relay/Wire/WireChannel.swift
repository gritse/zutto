//
//  WireChannel.swift
//  Hangar
//

/// What a frame of the session protocol is about. A channel says what a frame carries,
/// and nothing about when it is handled: each direction is one queue, read in the order
/// it was written.
///
/// herdr-core gives every attached terminal a channel of its own (`schema/README.md`
/// at `d214843`). A session has one terminal and one window, so the numbers are fixed.
nonisolated enum WireChannel: UInt32, Sendable {
    /// Messages, as JSON, and the end of the connection.
    case control = 0

    /// The terminal's bytes: what the shell printed for the window, and what the
    /// window writes to the shell. Credit is counted here.
    case terminal = 1

    /// The bytes of a paint, ahead of the message that says how they divide.
    case paint = 2

    /// The app's own text for the terminal, to the session and back in order with
    /// what the shell prints.
    case appText = 3
}
