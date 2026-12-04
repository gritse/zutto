//
//  SessionReadiness.swift
//  Hangar
//

/// What a session says to whoever started it, once: that it listens, or why it cannot.
/// It is one line, on a pipe the two share. A pipe that ends without a line means that
/// the session ended before it said anything.
nonisolated enum SessionReadiness: Equatable, Sendable {
    /// The session listens on its socket: a window can connect.
    case ready

    /// The session could not listen, for this reason, and has ended.
    case failed(String)

    private static let readyWord = "ready"
    private static let failurePrefix = "error: "

    /// The line as it is written, with its end.
    var line: String {
        switch self {
        case .ready:
            Self.readyWord + "\n"

        case .failed(let reason):
            Self.failurePrefix + reason + "\n"
        }
    }

    /// Reads a line, with or without its end.
    ///
    /// - Returns: `nil` for a line that is neither.
    init?(line: String) {
        let line = line.last == "\n" ? String(line.dropLast()) : line

        if line == Self.readyWord {
            self = .ready
        } else if line.hasPrefix(Self.failurePrefix) {
            self = .failed(String(line.dropFirst(Self.failurePrefix.count)))
        } else {
            return nil
        }
    }
}
