//
//  WindowRequestFramesTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a window tells a session, written as frames and read back.
struct WindowRequestFramesTests {
    private static let requests: [WindowRequest] = [
        .hello(.sample),
        .start(.sample),
        .start(ShellStart()),
        .start(ShellStart(directory: "/srv/www", terminalEnvironment: ["TERM=xterm-256color"])),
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

    // MARK: Numbers out of bounds

    private func resize(cols: Int = 120, rows: Int = 40, cellWidth: Int = 16, cellHeight: Int = 36) -> WireFrame {
        controlFrame(#"{"size":{"cell_height":\#(cellHeight),"cell_width":\#(cellWidth),"cols":\#(cols),"rows":\#(rows)},"type":"resize"}"#)
    }

    /// A size becomes a terminal's buffers, so one that no window has is refused
    /// where it is read, and never reaches a terminal.
    @Test(arguments: [0, -1, 4097, 65536, 1_000_000_000, Int.max])
    func sizeWithColumnsOrRowsOutOfBoundsIsRefused(count: Int) {
        #expect(throws: WireError.malformedMessage("a terminal of \(count) by 40 cells is out of range")) {
            try WindowRequest.decode(resize(cols: count))
        }

        #expect(throws: WireError.malformedMessage("a terminal of 120 by \(count) cells is out of range")) {
            try WindowRequest.decode(resize(rows: count))
        }
    }

    @Test(arguments: [-1, 4097, Int.max])
    func sizeWithACellOutOfBoundsIsRefused(pixels: Int) {
        #expect(throws: WireError.self) {
            try WindowRequest.decode(resize(cellWidth: pixels))
        }

        #expect(throws: WireError.self) {
            try WindowRequest.decode(resize(cellHeight: pixels))
        }
    }

    @Test func sizeAtTheBoundsIsTaken() throws {
        #expect(try WindowRequest.decode(resize(cols: 1, rows: 1, cellWidth: 0, cellHeight: 0))
            == .resize(TerminalSize(cols: 1, rows: 1, cellWidth: 0, cellHeight: 0)))
        #expect(try WindowRequest.decode(resize(cols: 4096, rows: 4096, cellWidth: 4096, cellHeight: 4096))
            == .resize(TerminalSize(cols: 4096, rows: 4096, cellWidth: 4096, cellHeight: 4096)))
    }

    /// What a window is about to tell is brought within the bounds first, so that its
    /// own session does not refuse it: the columns and rows, and a cell beyond the
    /// bounds is told as not known.
    @Test func sizeIsBroughtWithinTheBoundsBeforeItIsSent() throws {
        let sizes = [
            TerminalSize(cols: 2, rows: 1, cellWidth: 2600, cellHeight: 5200),
            TerminalSize(cols: 0, rows: -3, cellWidth: 16, cellHeight: 36),
            TerminalSize(cols: 100_000, rows: .max, cellWidth: -1, cellHeight: 36),
            TerminalSize(cols: .min, rows: 5000, cellWidth: .max, cellHeight: .max),
        ]

        #expect(sizes.map(WireLimits.fitting) == [
            TerminalSize(cols: 2, rows: 1, cellWidth: 0, cellHeight: 0),
            TerminalSize(cols: 1, rows: 1, cellWidth: 16, cellHeight: 36),
            TerminalSize(cols: 4096, rows: 4096, cellWidth: 0, cellHeight: 0),
            TerminalSize(cols: 1, rows: 4096, cellWidth: 0, cellHeight: 0),
        ])

        for size in sizes {
            #expect(try WindowRequest.resize(WireLimits.fitting(size)).frames.requests() == [.resize(WireLimits.fitting(size))])
        }
    }

    @Test func sizeWithinTheBoundsIsSentAsItIs() {
        #expect(WireLimits.fitting(.sample) == .sample)
        #expect(WireLimits.fitting(TerminalSize(cols: 4096, rows: 1, cellWidth: 4096, cellHeight: 0))
            == TerminalSize(cols: 4096, rows: 1, cellWidth: 4096, cellHeight: 0))
    }

    /// The headless terminal takes a palette of 16 colors and leaves any other
    /// alone without a word, so another count is refused, and not lost.
    @Test(arguments: [0, 15, 17, 256])
    func paletteThatIsNotSixteenColorsIsRefused(count: Int) {
        var colors = WindowColors.sample

        colors.palette = [WindowColor](repeating: colors.foreground, count: count)

        #expect(throws: WireError.malformedMessage("a palette of \(count) colors, and not 16")) {
            try WindowRequest.restyle(colors).frames.requests()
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
