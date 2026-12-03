//
//  WindowRequestFramesTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// What a window tells a session, written as frames and read back.
struct WindowRequestFramesTests {
    private static let requests: [WindowRequest] = [
        .hello(.sample),
        .start(.sample),
        .write(Array("ls\r".utf8)),
        .write([]),
        .resize(.sample),
        .restyle(.sample),
        .attach,
        .detach,
        .show(Array("\r\nThe shell ended.\r\n".utf8)),
        .show([]),
        .clearProgramStatus,
        .giveBack(1),
        .giveBack(70000),
        .terminate,
        .close,
    ]

    @Test(arguments: requests)
    func requestComesBackFromItsFrames(request: WindowRequest) throws {
        #expect(try request.frames.requests() == [request])
    }

    /// The frames of all of them, sent as one stream and cut into chunks of seven
    /// bytes, are still all of them, in order.
    @Test func requestsComeBackInOrderFromOneStream() throws {
        let stream = Self.requests.flatMap(\.frames).flatMap(\.encoded)
        var reader = WireFrameReader()
        var frames: [WireFrame] = []
        var rest = stream[...]

        while !rest.isEmpty {
            frames += try reader.read(Array(rest.prefix(7)))
            rest = rest.dropFirst(7)
        }

        #expect(try frames.requests() == Self.requests)
        #expect(reader.isBetweenFrames)
    }

    // MARK: Where each travels

    @Test func whatIsTypedTravelsAsBytesOnTheTerminalsChannel() {
        #expect(WindowRequest.write([108, 115]).frames == [WireFrame(.terminal, payload: [108, 115])])
    }

    @Test func whatTheAppShowsTravelsAsBytesOnAChannelOfItsOwn() {
        #expect(WindowRequest.show([104, 105]).frames == [WireFrame(.appText, payload: [104, 105])])
    }

    @Test func creditTravelsAsANumberOfFourBytes() {
        #expect(WindowRequest.giveBack(0x0102_0304).frames == [
            WireFrame(.terminal, kind: WireFrame.credit, payload: [4, 3, 2, 1]),
        ])
    }

    /// Nothing shown is not worth a frame, and what was never shown is not given back.
    @Test func creditForNothingIsNotSent() {
        #expect(WindowRequest.giveBack(0).frames.isEmpty)
        #expect(WindowRequest.giveBack(-5).frames.isEmpty)
    }

    @Test func lettingGoIsAnEmptyCloseOnTheControlChannel() {
        #expect(WindowRequest.close.frames == [WireFrame(.control, kind: WireFrame.close, payload: [])])
    }

    @Test func aCallWithoutArgumentsIsItsTypeAlone() {
        #expect(WindowRequest.attach.frames == [controlFrame(#"{"type":"attach"}"#)])
        #expect(WindowRequest.clearProgramStatus.frames == [controlFrame(#"{"type":"clear_program_status"}"#)])
    }

    /// A paste of more than a megabyte goes in several frames, and arrives as several
    /// writes that are the paste when put together.
    @Test func writeAboveAMegabyteGoesInSeveralFrames() throws {
        let paste = (0..<(WireFrame.dataLimit * 2 + 300)).map { UInt8(truncatingIfNeeded: $0 % 251) }
        let frames = WindowRequest.write(paste).frames

        let written = try frames.requests().flatMap { request -> [UInt8] in
            if case .write(let bytes) = request { bytes } else { [] }
        }

        #expect(frames.map(\.payload.count) == [WireFrame.dataLimit, WireFrame.dataLimit, 300])
        #expect(written == paste)
    }

    // MARK: What cannot be read

    @Test func messageThatIsNotJSONIsRefused() {
        #expect(throws: WireError.self) {
            try WindowRequest.decode(controlFrame(#"{"type":"attach""#))
        }

        #expect(throws: WireError.self) {
            try WindowRequest.decode(controlFrame(""))
        }
    }

    @Test func messageWithoutATypeIsRefused() {
        #expect(throws: WireError.self) {
            try WindowRequest.decode(controlFrame(#"{"size":{"cols":1,"rows":1,"cell_width":0,"cell_height":0}}"#))
        }
    }

    @Test(arguments: ["hello", "start", "resize", "restyle"])
    func messageOfAKnownTypeWithoutItsBodyIsRefused(type: String) {
        #expect(throws: WireError.missingBody(type: type)) {
            try WindowRequest.decode(controlFrame(#"{"type":"\#(type)"}"#))
        }
    }

    @Test func messageWhoseBodyHasTheWrongShapeIsRefused() {
        #expect(throws: WireError.self) {
            try WindowRequest.decode(controlFrame(#"{"type":"resize","size":{"cols":"wide","rows":1}}"#))
        }
    }

    @Test(arguments: [0, 3, 5])
    func creditThatIsNotFourBytesIsRefused(count: Int) {
        let frame = WireFrame(.terminal, kind: WireFrame.credit, payload: [UInt8](repeating: 1, count: count))

        #expect(throws: WireError.malformedCredit(count)) {
            try WindowRequest.decode(frame)
        }
    }

    // MARK: What is skipped

    /// A newer window may say what this build does not know. It is not an error.
    @Test func unknownTypeOfMessageIsSkipped() throws {
        #expect(try WindowRequest.decode(controlFrame(#"{"type":"focus","focused":true}"#)) == nil)
    }

    @Test func unknownKindOfFrameIsSkipped() throws {
        #expect(try WindowRequest.decode(WireFrame(.terminal, kind: 6, payload: [27, 91, 73])) == nil)
        #expect(try WindowRequest.decode(WireFrame(.control, kind: 3, payload: [80, 0, 24, 0])) == nil)
    }

    @Test func unknownChannelIsSkipped() throws {
        #expect(try WindowRequest.decode(WireFrame(channel: 9, kind: WireFrame.data, payload: [1])) == nil)
    }

    /// Nothing a window sends on the paint's channel means anything.
    @Test func bytesOnTheChannelOfThePaintAreSkipped() throws {
        #expect(try WindowRequest.decode(WireFrame(.paint, payload: [1])) == nil)
    }
}
