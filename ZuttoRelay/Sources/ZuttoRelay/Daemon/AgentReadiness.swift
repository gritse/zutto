//
//  AgentReadiness.swift
//  Zutto
//

/// What a daemon that `connect` started says to it, once, on the descriptor
/// `--ready-fd` names: that it serves the catalog, that another agent keeps it, or why
/// it cannot serve it. One line; a pipe that ends without one means that the daemon
/// ended before it said anything.
///
/// The two that speak here are one program, `zutto-session connect` and the `daemon`
/// it started: the words are nobody else's to read, and no contract.
public nonisolated enum AgentReadiness: Equatable, Sendable {
    /// It keeps the catalog, and listens on the agent's socket.
    case serving

    /// Another agent keeps the catalog, and this one has ended.
    case kept

    /// It cannot serve the catalog, for this reason.
    case failed(String)

    private static let servingWord = "serving"
    private static let keptWord = "kept"
    private static let failurePrefix = "error: "

    /// The line as it is written, with its end.
    public var line: String {
        switch self {
        case .serving:
            Self.servingWord + "\n"

        case .kept:
            Self.keptWord + "\n"

        case .failed(let reason):
            Self.failurePrefix + reason + "\n"
        }
    }

    /// Reads a line, with or without its end.
    ///
    /// - Returns: `nil` for a line that is none of these.
    public init?(line: String) {
        let line = line.last == "\n" ? String(line.dropLast()) : line

        if line == Self.servingWord {
            self = .serving
        } else if line == Self.keptWord {
            self = .kept
        } else if line.hasPrefix(Self.failurePrefix) {
            self = .failed(String(line.dropFirst(Self.failurePrefix.count)))
        } else {
            return nil
        }
    }

    /// Says it on a descriptor, and closes it. One short line into an empty pipe is
    /// written whole, or not at all when whoever reads it is gone, which ends nothing.
    public func say(on descriptor: Int32) {
        let bytes = Array(line.utf8)

        _ = bytes.withUnsafeBytes { buffer in
            Platform.write(descriptor, buffer.baseAddress, buffer.count)
        }

        _ = Platform.close(descriptor)
    }
}
