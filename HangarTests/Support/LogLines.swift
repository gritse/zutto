//
//  LogLines.swift
//  HangarTests
//

import Synchronization

/// Keeps the lines that something of the session side wrote to its log, which it is
/// handed as a closure. They are written on any thread, and read by the test.
nonisolated final class LogLines: Sendable {
    private let written = Mutex<[String]>([])

    /// Every line so far, in order.
    var lines: [String] {
        written.withLock { $0 }
    }

    /// The closure to hand to whatever logs.
    var log: @Sendable (String) -> Void {
        { [self] line in
            written.withLock { $0.append(line) }
        }
    }

    /// Whether a line so far has this text in it.
    func contains(_ text: String) -> Bool {
        lines.contains { $0.contains(text) }
    }
}
