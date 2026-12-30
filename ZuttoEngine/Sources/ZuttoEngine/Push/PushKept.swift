//
//  PushKept.swift
//  ZuttoEngine
//

/// Where one thing the phone keeps for its messages stands: what is there, and what is on
/// its way there. What it is to say is in the state beside it (`PushState`).
nonisolated struct PushKept<Value: Equatable & Sendable>: Equatable, Sendable {
    enum Reading: Equatable, Sendable {
        /// It was not handed out yet, and is asked for again when the app is in front.
        case awaited
        case underWay
        case done

        /// A newer app wrote it. It is not written over, and nobody is told anything.
        case fromANewerApp
    }

    var reading = Reading.awaited

    /// What is there; `nil` when that is nothing this app can read.
    var value: Value?

    /// What is being written.
    var writing: Value?

    /// Whether the last writing failed: it is tried again when the app is in front.
    var hasFailed = false

    /// Whether it is not known yet what is there.
    var isAwaited: Bool {
        reading == .awaited || reading == .underWay
    }

    /// Has this written, unless it is there, or something is being written, or that failed.
    ///
    /// - Returns: Whether it is to be written now.
    mutating func write(_ value: Value) -> Bool {
        guard writing == nil, !hasFailed, value != self.value else {
            return false
        }

        writing = value

        return true
    }

    mutating func wrote(succeeded: Bool) {
        if succeeded {
            value = writing
        }

        hasFailed = !succeeded
        writing = nil
    }
}
