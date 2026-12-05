//
//  WireFrameReader.swift
//  Hangar
//

/// Finds the frames in what a peer sent, which arrives in chunks cut anywhere: in the
/// middle of a header, or of a payload, or with several frames in one.
///
/// It keeps the part of a frame that has arrived until the rest does. After it threw,
/// it is not to be used again: the connection is over.
public nonisolated struct WireFrameReader {
    /// The start of a frame whose rest has not arrived.
    private var pending: [UInt8] = []

    /// A reader that has taken nothing yet.
    public init() {}

    /// Whether everything that was read so far ended with a whole frame. A connection
    /// that ends while this is false was cut inside a frame.
    public var isBetweenFrames: Bool {
        pending.isEmpty
    }

    /// Takes the next chunk.
    ///
    /// - Returns: The frames that are whole now, in order.
    /// - Throws: `WireError.frameTooLarge` for a frame that announces more than a
    ///   frame may carry. That is found when its header is whole, so of such a payload
    ///   no more is ever held than came in the chunk with the header's last byte.
    public mutating func read(_ chunk: [UInt8]) throws(WireError) -> [WireFrame] {
        // What comes in whole frames, as most of what a pipe delivers does, is not copied
        // into the buffer first.
        guard !pending.isEmpty else {
            let (frames, used) = try Self.frames(in: chunk[...])

            pending = Array(chunk[used...])

            return frames
        }

        pending.append(contentsOf: chunk)

        let (frames, used) = try Self.frames(in: pending[...])

        pending.removeFirst(used)

        return frames
    }

    /// The whole frames at the start of some bytes, and how many bytes they take.
    private static func frames(in bytes: ArraySlice<UInt8>) throws(WireError) -> (frames: [WireFrame], used: Int) {
        var frames: [WireFrame] = []
        var rest = bytes

        while rest.count >= WireFrame.headerSize {
            let header = rest.prefix(WireFrame.headerSize)

            guard let channel = WireFrame.littleEndian(header.prefix(4)), let length = WireFrame.littleEndian(header.suffix(4)) else {
                break
            }

            guard length <= WireFrame.maxPayload else {
                throw .frameTooLarge(Int(length))
            }

            let size = WireFrame.headerSize + Int(length)

            guard rest.count >= size else {
                break
            }

            let payload = Array(rest.prefix(size).dropFirst(WireFrame.headerSize))

            frames.append(WireFrame(channel: channel, kind: header[header.startIndex + 4], payload: payload))
            rest = rest.dropFirst(size)
        }

        return (frames, bytes.count - rest.count)
    }
}
