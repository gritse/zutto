//
//  WireFrame.swift
//  Hangar
//

/// One frame of the session protocol, which is what travels between a window and the
/// session of a tab: nine bytes that say what follows, and a payload.
///
/// ```
/// [channel u32 LE][kind u8][length u32 LE][payload]
/// ```
///
/// herdr-core's framing (`wire.rs` 33–50 at `d214843`), with its numbers for the three
/// kinds used here. Its kinds 3 to 6 are left free: a size and the window's colors go
/// as messages, and 6 is kept for the answers of the window's terminal (issue 76).
public nonisolated struct WireFrame: Equatable, Sendable {
    var channel: UInt32
    var kind: UInt8
    var payload: [UInt8]

    /// How many bytes come before the payload.
    static let headerSize = 9

    /// The most a payload may hold. A frame that announces more is refused when its
    /// header is read, before any of it is kept.
    static let maxPayload = 16 << 20

    /// The most a sender puts into one frame of data. More is split, so that no frame
    /// holds up what follows it for long, and none comes near `maxPayload`.
    static let dataLimit = 1 << 20

    /// Payload bytes: a message on the control channel, bytes for a terminal elsewhere.
    static let data: UInt8 = 0

    /// Four bytes, a `u32 LE`: the receiver has shown this many bytes of data.
    static let credit: UInt8 = 1

    /// The connection is over. Empty from a window, a reason as JSON from a session.
    static let close: UInt8 = 2

    init(channel: UInt32, kind: UInt8, payload: [UInt8]) {
        self.channel = channel
        self.kind = kind
        self.payload = payload
    }

    init(_ channel: WireChannel, kind: UInt8 = WireFrame.data, payload: [UInt8] = []) {
        self.init(channel: channel.rawValue, kind: kind, payload: payload)
    }

    /// The frame as it travels: the header, then the payload.
    var encoded: [UInt8] {
        Self.encoded([self])
    }

    /// Frames as they travel, one after the other, for one call of a transport's `send`.
    public static func encoded(_ frames: [WireFrame]) -> [UInt8] {
        var bytes: [UInt8] = []

        bytes.reserveCapacity(frames.reduce(0) { $0 + headerSize + $1.payload.count })

        for frame in frames {
            bytes.append(contentsOf: littleEndian(frame.channel))
            bytes.append(frame.kind)
            bytes.append(contentsOf: littleEndian(UInt32(clamping: frame.payload.count)))
            bytes.append(contentsOf: frame.payload)
        }

        return bytes
    }

    /// Bytes as frames of data on a channel: one frame, or several when there are more
    /// bytes than a frame takes. No bytes make one empty frame, which says something
    /// too: the shell printed, and nothing of it is to show.
    static func split(_ bytes: ArraySlice<UInt8>, on channel: WireChannel) -> [WireFrame] {
        guard bytes.count > dataLimit else {
            return [WireFrame(channel, payload: Array(bytes))]
        }

        var frames: [WireFrame] = []
        var rest = bytes

        while !rest.isEmpty {
            frames.append(WireFrame(channel, payload: Array(rest.prefix(dataLimit))))
            rest = rest.dropFirst(dataLimit)
        }

        return frames
    }

    /// A number as its four bytes, lowest first.
    static func littleEndian(_ number: UInt32) -> [UInt8] {
        [
            UInt8(truncatingIfNeeded: number),
            UInt8(truncatingIfNeeded: number >> 8),
            UInt8(truncatingIfNeeded: number >> 16),
            UInt8(truncatingIfNeeded: number >> 24),
        ]
    }

    /// The number four bytes stand for, lowest first, or `nil` when there are not four.
    /// It is put together from the bytes one by one, and not read from memory, so it is
    /// the same on every machine.
    static func littleEndian(_ bytes: ArraySlice<UInt8>) -> UInt32? {
        guard bytes.count == 4 else {
            return nil
        }

        var number: UInt32 = 0

        for (place, byte) in bytes.enumerated() {
            number |= UInt32(byte) << (8 * UInt32(place))
        }

        return number
    }
}
