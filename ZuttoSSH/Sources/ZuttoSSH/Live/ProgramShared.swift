//
//  ProgramShared.swift
//  Zutto
//

internal import Synchronization

/// What of a program is asked from any thread: whether it was closed here, and what it
/// wrote to its standard error.
final class ProgramShared: Sendable {
    /// The most kept of what the program says on its standard error.
    static let longestSaid = 16 << 10

    private let closed = Mutex(false)
    private let complaints = Mutex<[UInt8]>([])

    var isClosed: Bool {
        closed.withLock { $0 }
    }

    var said: String {
        String(decoding: complaints.withLock { $0 }, as: UTF8.self)
    }

    /// - Returns: Whether this was the first to close it.
    func close() -> Bool {
        closed.withLock { closed in
            defer { closed = true }

            return !closed
        }
    }

    func complained(_ bytes: some Sequence<UInt8>) {
        complaints.withLock { said in
            said.append(contentsOf: bytes.prefix(max(Self.longestSaid - said.count, 0)))
        }
    }
}
