//
//  DaemonLineReader.swift
//  Hangar
//

/// Reads one line after another from what a connection receives, each as
/// `DaemonLine` writes it: the agent's socket carries many lines each way on one
/// connection, where the daemon's per-build socket carries one.
///
/// A line has a limit, which whoever reads may raise: the agent's socket takes
/// `DaemonLine.maxLength` until a connection said `hello` with a version, and
/// `longLength` after it, as a snapshot or the answer to `list` is long.
public nonisolated struct DaemonLineReader {
    /// How many bytes a line may have on a connection that said `hello` with a
    /// version.
    public static let longLength = 1 << 20

    /// How many bytes the next line may have, without its end.
    public var maxLength: Int

    private var chunks: AsyncStream<[UInt8]>.AsyncIterator
    private var bytes: [UInt8] = []

    /// How many of `bytes` are known to have no end of a line among them.
    private var scanned = 0

    public init(_ received: AsyncStream<[UInt8]>, maxLength: Int = DaemonLine.maxLength) {
        chunks = received.makeAsyncIterator()
        self.maxLength = maxLength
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

            bytes += chunk
        }
    }

    private static let newline = UInt8(ascii: "\n")
}
