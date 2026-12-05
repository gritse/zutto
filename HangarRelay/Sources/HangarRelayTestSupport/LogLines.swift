//
//  LogLines.swift
//  HangarTests
//

import Synchronization
@testable import HangarRelay

/// Keeps the lines that something of the session side wrote to its log, which it is
/// handed. They are written on any thread, and read by the test.
nonisolated final class LogLines: Sendable {
    /// One line, with how much it matters.
    private struct Line {
        let level: SessionLog.Level
        let text: String
    }

    private let written = Mutex<[Line]>([])

    /// Every line so far, in order.
    var lines: [String] {
        written.withLock { $0.map(\.text) }
    }

    /// The lines that say something went wrong, in order.
    var errors: [String] {
        written.withLock { lines in
            lines.filter { $0.level == .error }.map(\.text)
        }
    }

    /// The log to hand to whatever logs.
    var log: SessionLog {
        SessionLog { [self] level, text in
            written.withLock { $0.append(Line(level: level, text: text)) }
        }
    }

    /// Whether a line so far has this text in it.
    func contains(_ text: String) -> Bool {
        lines.contains { $0.contains(text) }
    }

    /// Whether a line that says something went wrong has this text in it.
    func hasError(_ text: String) -> Bool {
        errors.contains { $0.contains(text) }
    }
}
