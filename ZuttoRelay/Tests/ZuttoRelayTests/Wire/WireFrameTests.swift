//
//  WireFrameTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

struct WireFrameTests {
    /// The header byte by byte: the channel and the length with their lowest byte first.
    @Test func frameIsItsHeaderAndItsPayload() {
        let frame = WireFrame(channel: 0x0403_0201, kind: 2, payload: [0xAA, 0xBB, 0xCC])

        #expect(frame.encoded == [0x01, 0x02, 0x03, 0x04, 0x02, 0x03, 0x00, 0x00, 0x00, 0xAA, 0xBB, 0xCC])
    }

    @Test func frameWithoutAPayloadIsItsHeader() {
        let frame = WireFrame(.terminal, kind: WireFrame.data)

        #expect(frame.encoded == [1, 0, 0, 0, 0, 0, 0, 0, 0])
        #expect(frame.encoded.count == WireFrame.headerSize)
    }

    /// herdr-core's numbers (`wire.rs` 39–45 at `d214843`), which a peer written
    /// against its schema would use.
    @Test func kindsAndLimitsAreTheOnesOfTheFraming() {
        #expect(WireFrame.data == 0)
        #expect(WireFrame.credit == 1)
        #expect(WireFrame.close == 2)
        #expect(WireFrame.maxPayload == 16_777_216)
        #expect(WireFrame.dataLimit == 1_048_576)
        #expect(WireChannel.control.rawValue == 0)
        #expect(WireChannel.terminal.rawValue == 1)
        #expect(WireChannel.paint.rawValue == 2)
        #expect(WireChannel.appText.rawValue == 3)
    }

    @Test func lengthIsWrittenLowestByteFirst() {
        let frame = WireFrame(.terminal, payload: [UInt8](repeating: 7, count: 0x01_02_03))

        #expect(Array(frame.encoded[5..<9]) == [0x03, 0x02, 0x01, 0x00])
    }

    @Test func numberIsReadFromFourBytesAndFromNoOtherCount() {
        #expect(WireFrame.littleEndian([0x78, 0x56, 0x34, 0x12][...]) == 0x1234_5678)
        #expect(WireFrame.littleEndian(WireFrame.littleEndian(UInt32.max)[...]) == .max)
        #expect(WireFrame.littleEndian([1, 2, 3][...]) == nil)
        #expect(WireFrame.littleEndian([1, 2, 3, 4, 5][...]) == nil)
    }

    // MARK: Data

    @Test func bytesThatFitGoInOneFrame() {
        let bytes = [UInt8](repeating: 65, count: WireFrame.dataLimit)

        #expect(WireFrame.split(bytes[...], on: .terminal) == [WireFrame(.terminal, payload: bytes)])
    }

    /// Nothing to show is still something to say.
    @Test func noBytesMakeOneEmptyFrame() {
        #expect(WireFrame.split([], on: .terminal) == [WireFrame(.terminal, payload: [])])
    }

    @Test func moreBytesThanAFrameTakesAreSplitInOrder() {
        let bytes = (0..<(2 * WireFrame.dataLimit + 5)).map { UInt8(truncatingIfNeeded: $0 / 7) }
        let frames = WireFrame.split(bytes[...], on: .appText)

        #expect(frames.map(\.payload.count) == [WireFrame.dataLimit, WireFrame.dataLimit, 5])
        #expect(frames.map(\.channel) == [3, 3, 3])
        #expect(frames.map(\.kind) == [0, 0, 0])
        #expect(frames.flatMap(\.payload) == bytes)
    }

    /// A slice that does not start at zero is split by its own bounds.
    @Test func sliceIsSplitFromWhereItStarts() {
        let bytes = [UInt8](repeating: 1, count: 10) + [UInt8](repeating: 2, count: WireFrame.dataLimit + 1)
        let frames = WireFrame.split(bytes[10...], on: .terminal)

        #expect(frames.map(\.payload.count) == [WireFrame.dataLimit, 1])
        #expect(frames.allSatisfy { $0.payload.allSatisfy { $0 == 2 } })
    }
}
