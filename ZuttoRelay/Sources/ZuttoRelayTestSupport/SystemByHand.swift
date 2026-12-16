//
//  SystemByHand.swift
//  ZuttoTests
//

import Foundation
@testable import ZuttoRelay

/// What a test asks each system in that system's own way: about a process and a file,
/// the calls whose names a test's helper has taken, where the tests keep their
/// sockets, and the numbers that differ. The session side's tests build for macOS and
/// for Linux, and this is the one place in them that knows which it is: each system's
/// answers are in a file of their own, `SystemByHand+Darwin.swift` and
/// `SystemByHand+Linux.swift`.
nonisolated enum SystemByHand {
    /// Sends a signal with `kill(2)`.
    @discardableResult
    static func kill(_ pid: pid_t, _ signal: Int32) -> Int32 {
        systemKill(pid, signal)
    }

    /// Whether the process that answers for a process to the system's privacy is
    /// another, as a test expects: on macOS, where a session answers for itself to
    /// it (`responsible(of:)`). Linux has no such thing, and every answer is right.
    static func answers(for pid: pid_t, as other: pid_t?) -> Bool {
        !Platform.sessionsAnswerToAnApp || responsible(of: pid) == other
    }

    /// Whether a process is there and has not ended: one that ended and that nobody
    /// has asked about yet still has its number, and counts as gone.
    static func isAlive(_ pid: pid_t) -> Bool {
        guard systemKill(pid, 0) == 0 || errno == EPERM else {
            return false
        }

        return !hasEnded(pid)
    }
}

// The system's call under a name of its own: inside `SystemByHand` the plain name
// means its own.

private func systemKill(_ pid: pid_t, _ signal: Int32) -> Int32 {
    kill(pid, signal)
}
