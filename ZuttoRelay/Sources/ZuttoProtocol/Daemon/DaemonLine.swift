//
//  DaemonLine.swift
//  Zutto
//

import Foundation

/// How the daemon and whoever asks it write to each other: a message is one line of
/// JSON, ended by a newline, and a connection carries one line each way.
///
/// A line has a limit, so that nobody is made to keep what never ends, and is waited
/// for no longer than a while.
public nonisolated enum DaemonLine {
    /// How many bytes a line may have, without its end.
    public static let maxLength = 4096

    /// What came of reading a line.
    public enum Read: Equatable, Sendable {
        /// A whole line, without its end.
        case line([UInt8])

        /// More bytes than a line may have, and no end among them.
        case tooLong

        /// The connection ended before a line was whole.
        case ended

        case nothingInTime
    }

    /// A message as its line, with the newline.
    public static func encoded<Message: Encodable>(_ message: Message) -> [UInt8] {
        let encoder = JSONEncoder()

        // The same message is the same line every time, and a path reads as one.
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

        // A value of ours that cannot be encoded is a mistake in it: an empty
        // object is still a line the other end can read.
        let json = (try? encoder.encode(message)) ?? Data("{}".utf8)

        return Array(json) + [newline]
    }

    /// A line read as a message, or `nil` when it is not one, as a line nested
    /// deeper than any message is (`DaemonLine+Nesting.swift`).
    public static func decoded<Message: Decodable>(_ type: Message.Type, from line: [UInt8]) -> Message? {
        guard !isNestedTooDeep(line) else {
            return nil
        }

        return try? JSONDecoder().decode(type, from: Data(line))
    }

    /// Reads the first line of what a connection receives.
    ///
    /// Whoever waited goes on when the time is up, and the reading ends when the
    /// connection does: the caller closes it.
    public static func read(from received: AsyncStream<[UInt8]>, within limit: Duration) async -> Read {
        let read = await TimeLimit.result(within: limit) {
            await line(in: received)
        }

        return read ?? .nothingInTime
    }

    private static let newline = UInt8(ascii: "\n")

    private static func line(in received: AsyncStream<[UInt8]>) async -> Read {
        var bytes: [UInt8] = []

        for await chunk in received {
            bytes += chunk

            if let end = bytes.firstIndex(of: newline) {
                return end <= maxLength ? .line(Array(bytes[..<end])) : .tooLong
            }

            guard bytes.count <= maxLength else {
                return .tooLong
            }
        }

        return .ended
    }
}
