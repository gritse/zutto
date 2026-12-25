//
//  DaemonLineReader.swift
//  Zutto
//

import Synchronization

/// Reads one line after another from what a connection receives, each as
/// `DaemonLine` writes it: the agent's socket carries many lines each way on one
/// connection, where the daemon's per-build socket carries one.
///
/// A line has a limit, which whoever reads may raise: the agent's socket takes
/// `DaemonLine.maxLength` until a connection said `hello` with a version, and
/// `longLength` after it, as a snapshot or the answer to `list` is long.
///
/// What arrived and was not read yet can have a limit too, the backlog: a peer that
/// sends faster than it is answered is given up (`overflowed`), rather than kept in
/// memory without end.
public nonisolated struct DaemonLineReader {
    /// How many bytes a line may have on a connection that said `hello` with a
    /// version: 8 MiB from 0.1.9, 2 MiB from 0.1.6 (catalog version 4), 1 MiB before.
    /// The fullest catalog, with every record its sessions' programs may report, does
    /// not fit in less (`CatalogLimits`). An end from 0.1.6 to 0.1.8 speaks version 4
    /// too, and closes the connection at a line over 2 MiB: a snapshot that long takes
    /// dozens of sessions whose programs report dozens of records each.
    public static let longLength = 8 << 20

    /// How many bytes the next line may have, without its end.
    public var maxLength: Int

    private var chunks: AsyncStream<[UInt8]>.AsyncIterator
    private let backlog: Backlog?
    private var bytes: [UInt8] = []

    /// How many of `bytes` are known to have no end of a line among them.
    private var scanned = 0

    /// - Parameters:
    ///   - backlog: How many bytes may have arrived and not been read, or `nil` for
    ///     no limit.
    ///   - overflowed: Called once, from any thread, when more did: whoever reads
    ///     closes the connection, and reading ends with what was taken before.
    public init(
        _ received: AsyncStream<[UInt8]>,
        maxLength: Int = DaemonLine.maxLength,
        backlog: Int? = nil,
        overflowed: @escaping @Sendable () -> Void = {}
    ) {
        self.maxLength = maxLength

        guard let backlog else {
            chunks = received.makeAsyncIterator()
            self.backlog = nil

            return
        }

        let counted = Backlog()
        let (relayed, relay) = AsyncStream.makeStream(of: [UInt8].self)

        Task {
            for await chunk in received {
                guard counted.add(chunk.count) <= backlog else {
                    overflowed()

                    break
                }

                relay.yield(chunk)
            }

            relay.finish()
        }

        chunks = relayed.makeAsyncIterator()
        self.backlog = counted
    }

    /// The next line, without its end. After `.tooLong` the lines that follow cannot
    /// be told apart: whoever reads closes the connection. `.ended` is the end of
    /// the connection; `.nothingInTime` never comes from here.
    public mutating func next() async -> DaemonLine.Read {
        while true {
            if let end = bytes[scanned...].firstIndex(of: Self.newline) {
                guard end <= maxLength else {
                    return .tooLong
                }

                let line = Array(bytes[..<end])

                bytes.removeFirst(end + 1)
                scanned = 0

                return .line(line)
            }

            scanned = bytes.count

            guard bytes.count <= maxLength else {
                return .tooLong
            }

            guard let chunk = await chunks.next() else {
                return .ended
            }

            _ = backlog?.add(-chunk.count)
            bytes += chunk
        }
    }

    private static let newline = UInt8(ascii: "\n")

    /// How many bytes arrived and were not taken by the reader yet.
    private final class Backlog: Sendable {
        private let count = Mutex(0)

        /// Adds to the count, and says what it is now.
        func add(_ bytes: Int) -> Int {
            count.withLock { count in
                count += bytes

                return count
            }
        }
    }
}
