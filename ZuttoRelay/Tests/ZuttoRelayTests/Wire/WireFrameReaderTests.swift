//
//  WireFrameReaderTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

struct WireFrameReaderTests {
    private static let frames = [
        WireFrame(.control, payload: Array(#"{"type":"attach"}"#.utf8)),
        WireFrame(.terminal, payload: []),
        WireFrame(.terminal, kind: WireFrame.credit, payload: [4, 0, 0, 0]),
        WireFrame(.paint, payload: [UInt8](repeating: 0x1B, count: 300)),
        WireFrame(channel: 77, kind: 9, payload: [1, 2, 3]),
    ]

    private static var stream: [UInt8] {
        frames.flatMap(\.encoded)
    }

    @Test func wholeFrameIsReadAtOnce() throws {
        var reader = WireFrameReader()

        #expect(try reader.read(Self.frames[0].encoded) == [Self.frames[0]])
        #expect(reader.isBetweenFrames)
    }

    @Test func severalFramesInOneChunkComeOutInOrder() throws {
        var reader = WireFrameReader()

        #expect(try reader.read(Self.stream) == Self.frames)
        #expect(reader.isBetweenFrames)
    }

    /// The stream is cut in two at every byte: inside the first header, inside each
    /// payload, and between frames.
    @Test func framesCutAtAnyByteAreTheSame() throws {
        let stream = Self.stream

        for cut in 0...stream.count {
            var reader = WireFrameReader()

            let first = try reader.read(Array(stream[..<cut]))
            let second = try reader.read(Array(stream[cut...]))

            #expect(first + second == Self.frames, "cut at \(cut)")
            #expect(reader.isBetweenFrames, "cut at \(cut)")
        }
    }

    @Test(arguments: [1, 2, 7, 9, 10, 64])
    func framesThatArriveInSmallChunksAreTheSame(size: Int) throws {
        var reader = WireFrameReader()
        var frames: [WireFrame] = []
        var rest = Self.stream[...]

        while !rest.isEmpty {
            frames += try reader.read(Array(rest.prefix(size)))
            rest = rest.dropFirst(size)
        }

        #expect(frames == Self.frames)
        #expect(reader.isBetweenFrames)
    }

    @Test func emptyChunkChangesNothing() throws {
        var reader = WireFrameReader()

        #expect(try reader.read([]).isEmpty)
        #expect(reader.isBetweenFrames)

        _ = try reader.read([1, 0])

        #expect(try reader.read([]).isEmpty)
        #expect(!reader.isBetweenFrames)
    }

    /// A connection that ends here was cut inside a frame.
    @Test func readerIsInsideAFrameUntilItsLastByteCame() throws {
        var reader = WireFrameReader()
        let frame = Self.frames[0].encoded

        #expect(reader.isBetweenFrames)
        #expect(try reader.read(Array(frame.prefix(4))).isEmpty)
        #expect(!reader.isBetweenFrames)
        #expect(try reader.read(Array(frame.dropFirst(4).dropLast())).isEmpty)
        #expect(!reader.isBetweenFrames)
        #expect(try reader.read([frame[frame.count - 1]]) == [Self.frames[0]])
        #expect(reader.isBetweenFrames)
    }

    // MARK: The largest frame

    private static func header(length: Int) -> [UInt8] {
        [1, 0, 0, 0, 0] + WireFrame.littleEndian(UInt32(length))
    }

    @Test func frameOfExactlyTheLargestSizeIsRead() throws {
        var reader = WireFrameReader()
        let payload = [UInt8](repeating: 66, count: WireFrame.maxPayload)

        #expect(try reader.read(Self.header(length: WireFrame.maxPayload)).isEmpty)

        let frames = try reader.read(payload)

        #expect(frames.count == 1)
        #expect(frames.first?.payload.count == WireFrame.maxPayload)
        #expect(reader.isBetweenFrames)
    }

    /// The header alone is enough to refuse it: none of the payload has come yet.
    @Test func frameOfOneByteMoreIsRefusedWhenItsHeaderIsRead() {
        var reader = WireFrameReader()

        #expect(throws: WireError.frameTooLarge(WireFrame.maxPayload + 1)) {
            try reader.read(Self.header(length: WireFrame.maxPayload + 1))
        }
    }

    @Test func frameThatIsTooLargeIsRefusedAlsoWhenItsHeaderCameInPieces() throws {
        var reader = WireFrameReader()
        let header = Self.header(length: Int(UInt32.max))

        #expect(try reader.read(Array(header.prefix(8))).isEmpty)

        #expect(throws: WireError.frameTooLarge(Int(UInt32.max))) {
            try reader.read(Array(header.suffix(1)))
        }
    }

    /// The frames before it in the same chunk are lost with it: the connection is over.
    @Test func frameThatIsTooLargeAfterAGoodOneFails() {
        var reader = WireFrameReader()

        #expect(throws: WireError.self) {
            try reader.read(Self.frames[0].encoded + Self.header(length: WireFrame.maxPayload + 1))
        }
    }
}
