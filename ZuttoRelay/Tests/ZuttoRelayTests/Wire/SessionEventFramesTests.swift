//
//  SessionEventFramesTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a session tells a window, written as frames and read back.
///
/// Escape sequences are written with `\u{1B}` for `ESC`.
struct SessionEventFramesTests {
    private static var paintWithoutSteps: RelayPaint {
        var paint = RelayPaint.sample

        paint.steps = []
        paint.title = nil
        paint.programStatus = []
        paint.fingerprint?.alternateScreen = nil
        paint.uncompared = []

        return paint
    }

    private static var paintWithoutAFingerprint: RelayPaint {
        var paint = RelayPaint.sample

        paint.fingerprint = nil

        return paint
    }

    private static let events: [SessionEvent] = [
        .output(.shellPrinted(Array("a\u{1B}\\b".utf8), read: 4)),
        .output(.shellPrinted([], read: 0)),
        .output(.appPrinted(Array("message".utf8))),
        .output(.appPrinted([])),
        .output(.processesChanged(ShellProcesses(shell: 4321, foreground: 4400))),
        .output(.processesChanged(ShellProcesses(shell: 0, foreground: -1))),
        .output(.processesChanged(nil)),
        .output(.shellFailedToStart("forkFailed(35)")),
        .output(.shellExited(code: 0)),
        .output(.shellExited(code: 3)),
        .output(.shellExited(code: nil)),
        .output(.painted(.sample)),
        .output(.painted(paintWithoutSteps)),
        .output(.painted(paintWithoutAFingerprint)),
        .output(.detached),
        .output(.titleChanged("~/work — \"quoted\" / 日本")),
        .output(.titleChanged("")),
        .output(.programStatusChanged([
            RelayProgramStatus(id: "", state: .blocked, app: "claude"),
            RelayProgramStatus(id: "task/1", state: .done, app: nil),
        ])),
        .output(.programStatusChanged([])),
        .output(.programStatusChanged([
            RelayProgramStatus(id: "", state: .idle, app: "claude", entered: [.working: 1000, .done: 2000, .idle: 3000]),
            RelayProgramStatus(id: "task/1", state: .blocked, app: nil, entered: [.blocked: Int.max]),
            RelayProgramStatus(id: "task/2", state: .error, app: nil),
        ])),
        .output(.alternateScreenChanged(true)),
        .output(.alternateScreenChanged(false)),
        .output(.directoryReported),
        .window("6B1F0C2D-0000-4000-8000-000000000001"),
        .window("window-3"),
        .window(""),
        .closed(WireClose(reason: WireClose.version, message: "another version")),
    ]

    /// Each one after the `hello` that has to come first.
    @Test(arguments: events)
    func eventComesBackFromItsFrames(event: SessionEvent) throws {
        let frames = SessionEvent.hello(.sample).frames + event.frames

        #expect(try frames.events() == [.hello(.sample), event])
    }

    @Test func eventsComeBackInOrderFromOneStream() throws {
        let all: [SessionEvent] = [.hello(.sample)] + Self.events
        let stream = all.flatMap(\.frames).flatMap(\.encoded)
        var reader = WireFrameReader()
        var frames: [WireFrame] = []
        var rest = stream[...]

        while !rest.isEmpty {
            frames += try reader.read(Array(rest.prefix(7)))
            rest = rest.dropFirst(7)
        }

        #expect(try frames.events() == all)
    }

    // MARK: What the shell printed

    /// How much the shell printed for an output does not travel: the window is told
    /// the bytes it got, and gives those back.
    @Test func outputArrivesWithTheCountOfItsOwnBytes() throws {
        let frames = SessionEvent.hello(.sample).frames + SessionEvent.output(.shellPrinted([65, 66], read: 900)).frames

        #expect(try frames.events().last == .output(.shellPrinted([65, 66], read: 2)))
    }

    /// The shell printed, and nothing of it is to show: an empty frame says so.
    @Test func outputWithNothingToShowIsOneEmptyFrame() {
        #expect(SessionEvent.output(.shellPrinted([], read: 16)).frames == [WireFrame(.terminal, payload: [])])
    }

    @Test func outputAboveAMegabyteArrivesInSeveralPieces() throws {
        let printed = (0..<(WireFrame.dataLimit + 10)).map { UInt8(truncatingIfNeeded: $0 % 251) }
        let frames = SessionEvent.hello(.sample).frames + SessionEvent.output(.shellPrinted(printed, read: printed.count)).frames

        let pieces = try frames.events().dropFirst().map { event -> [UInt8] in
            if case .output(.shellPrinted(let bytes, let read)) = event, read == bytes.count { bytes } else { [] }
        }

        #expect(pieces.map(\.count) == [WireFrame.dataLimit, 10])
        #expect(pieces.flatMap(\.self) == printed)
    }

    // MARK: The paint

    /// The steps' bytes go ahead, one after the other, and the message follows.
    @Test func paintIsItsBytesAndThenItsMessage() throws {
        let frames = SessionEvent.output(.painted(.sample)).frames
        let bytes = Array("behind\u{1B}[?1049hin front".utf8)

        #expect(frames.count == 2)
        #expect(frames.first == WireFrame(.paint, payload: bytes))
        #expect(frames.last?.channel == WireChannel.control.rawValue)
        #expect(String(decoding: try #require(frames.last).payload, as: UTF8.self).contains(#""steps":[{"bytes":6,"cols":80,"rows":24},{"bytes":16,"cols":120,"rows":40}]"#))
    }

    @Test func paintWithoutBytesIsItsMessageAlone() {
        #expect(SessionEvent.output(.painted(Self.paintWithoutSteps)).frames.count == 1)
    }

    /// A scrollback's worth of paint goes in frames of a megabyte, and is whole again.
    @Test func paintAboveAMegabyteComesBackWhole() throws {
        var paint = RelayPaint.sample

        paint.steps[1].bytes = (0..<(3 * WireFrame.dataLimit)).map { UInt8(truncatingIfNeeded: $0 % 253) }

        let frames = SessionEvent.hello(.sample).frames + SessionEvent.output(.painted(paint)).frames

        #expect(frames.count == 6)
        #expect(try frames.events().last == .output(.painted(paint)))
    }

    /// A window with another build of SwiftTerm makes its fingerprints another way,
    /// so the session's is dropped, and nothing is compared.
    @Test func fingerprintIsDroppedWhenTheSessionReadsWithAnotherEmulator() throws {
        let frames = SessionEvent.hello(.sample).frames + SessionEvent.output(.painted(.sample)).frames
        var expected = RelayPaint.sample

        expected.fingerprint = nil

        #expect(try frames.events(emulator: "SwiftTerm+000000000000:").last == .output(.painted(expected)))
        #expect(try frames.events(emulator: WireHello.sample.emulator).last == .output(.painted(.sample)))
    }

    /// A part of the fingerprint this build does not know is left out, not an error.
    @Test func unknownPartOfTheFingerprintIsLeftOut() throws {
        let json = #"{"paint":{"alternate_screen":false,"program_status":[],"steps":[],"uncompared":["cursor","images"]},"type":"painted"}"#
        let events = try (SessionEvent.hello(.sample).frames + [controlFrame(json)]).events()

        guard case .output(.painted(let paint)) = events.last else {
            Issue.record("A paint was to come out, but \(events) did")
            return
        }

        #expect(paint.uncompared == [.cursor])
        #expect(paint.fingerprint == nil)
        #expect(paint.steps.isEmpty)
    }

    /// Another emulator may make its fingerprint of other parts, or write its numbers
    /// another way. Then the paint is read, and is not compared.
    @Test(arguments: [
        #""fingerprint":{"screen":"12","cursor":"0000000000000001","modes":"0000000000000001","colors":"0000000000000001"}"#,
        #""fingerprint":{"rows":"0000000000000001"}"#,
        #""fingerprint":"none""#,
    ])
    func fingerprintThatCannotBeReadCountsAsAbsent(fingerprint: String) throws {
        let json = #"{"paint":{"alternate_screen":false,\#(fingerprint),"program_status":[],"steps":[],"uncompared":[]},"type":"painted"}"#
        let events = try (SessionEvent.hello(.sample).frames + [controlFrame(json)]).events()

        guard case .output(.painted(let paint)) = events.last else {
            Issue.record("A paint was to come out, but \(events) did")
            return
        }

        #expect(paint.fingerprint == nil)
    }

    /// A session that does not say which emulator it reads with is equal to none,
    /// also for a window that would not say either.
    @Test func fingerprintIsDroppedWhenTheSessionDoesNotSayItsEmulator() throws {
        let hello = controlFrame(#"{"hello":{"min_version":1,"version":1},"type":"hello"}"#)
        let frames = [hello] + SessionEvent.output(.painted(.sample)).frames

        for emulator in ["", WireHello.sample.emulator] {
            guard case .output(.painted(let paint)) = try frames.events(emulator: emulator).last else {
                Issue.record("A paint was to come out")
                return
            }

            #expect(paint.fingerprint == nil)
        }
    }

    // MARK: What programs report

    /// A newer session may tell a state this build does not know. That record is
    /// left out, and the others in the message are read, as is the message.
    @Test func statusRecordWithAnUnknownStateIsLeftOut() throws {
        let json = #"{"program_status":[{"id":"","state":"paused","app":"claude"},{"id":"task/1","state":"done"}],"type":"program_status"}"#

        #expect(try Self.events(after: [controlFrame(json)]).last == .output(.programStatusChanged([
            RelayProgramStatus(id: "task/1", state: .done, app: nil),
        ])))
    }

    @Test func statusRecordWithAnUnknownStateIsLeftOutOfAPaintToo() throws {
        let json = #"{"paint":{"alternate_screen":false,"program_status":[{"id":"","state":"paused"},{"id":"","state":"working","app":"test"}],"steps":[],"uncompared":[]},"type":"painted"}"#

        guard case .output(.painted(let paint)) = try Self.events(after: [controlFrame(json)]).last else {
            Issue.record("A paint was to come out")
            return
        }

        #expect(paint.programStatus == [RelayProgramStatus(id: "", state: .working, app: "test")])
    }

    /// A record that is not one at all is still an error.
    @Test func statusRecordWithoutAStateIsRefused() {
        #expect(throws: WireError.self) {
            try Self.events(after: [controlFrame(#"{"program_status":[{"id":""}],"type":"program_status"}"#)])
        }
    }

    // MARK: When a state began

    private static func status(_ record: String) -> WireFrame {
        controlFrame(#"{"program_status":[\#(record)],"type":"program_status"}"#)
    }

    /// A record without times is written as before them, and one from a session
    /// before them is read as having none.
    @Test func statusRecordWithoutTimesIsWrittenAndReadAsBefore() throws {
        let record = RelayProgramStatus(id: "", state: .working, app: "claude")
        let frame = Self.status(#"{"app":"claude","id":"","state":"working"}"#)

        #expect(SessionEvent.output(.programStatusChanged([record])).frames == [frame])
        #expect(try Self.events(after: [frame]).last == .output(.programStatusChanged([record])))
    }

    @Test func statusRecordWithAFieldThisBuildDoesNotKnowIsReadWithItsTimes() throws {
        let frame = Self.status(#"{"entered":{"working":1000},"history":[{"state":"idle","at":5}],"id":"","state":"working"}"#)

        #expect(try Self.events(after: [frame]).last == .output(.programStatusChanged([
            RelayProgramStatus(id: "", state: .working, app: nil, entered: [.working: 1000]),
        ])))
    }

    /// A newer session may say when a state began that this build does not know:
    /// that time is left out, and the record's others are read.
    @Test func timeOfAnUnknownStateIsLeftOut() throws {
        let frame = Self.status(#"{"entered":{"paused":1500,"working":1000},"id":"","state":"working"}"#)

        #expect(try Self.events(after: [frame]).last == .output(.programStatusChanged([
            RelayProgramStatus(id: "", state: .working, app: nil, entered: [.working: 1000]),
        ])))
    }

    @Test(arguments: [0, -1, Int.min])
    func timeThatIsNotAfter1970IsLeftOut(time: Int) throws {
        let frame = Self.status(#"{"entered":{"done":2000,"working":\#(time)},"id":"","state":"done"}"#)

        #expect(try Self.events(after: [frame]).last == .output(.programStatusChanged([
            RelayProgramStatus(id: "", state: .done, app: nil, entered: [.done: 2000]),
        ])))
    }

    @Test func recordWhoseTimesAreAllLeftOutHasNone() throws {
        let frames = [
            Self.status(#"{"entered":{"paused":1500,"working":0},"id":"","state":"working"}"#),
            Self.status(#"{"entered":{},"id":"","state":"working"}"#),
        ]

        for frame in frames {
            #expect(try Self.events(after: [frame]).last == .output(.programStatusChanged([
                RelayProgramStatus(id: "", state: .working, app: nil),
            ])))
        }
    }

    /// The times are an object of whole numbers for good: anything else there makes
    /// the message one that cannot be read.
    @Test(arguments: [
        #"{"working":"1000"}"#,
        #"{"working":1000.5}"#,
        #"{"working":null}"#,
        #"{"working":9223372036854775808}"#,
        #"[1000]"#,
        "1000",
    ])
    func timesThatAreNoObjectOfWholeNumbersAreRefused(entered: String) {
        #expect(throws: WireError.self) {
            try Self.events(after: [Self.status(#"{"entered":\#(entered),"id":"","state":"working"}"#)])
        }
    }

    /// The fullest report a terminal keeps, 256 records with the longest `id` and
    /// `app` it takes (128 and 32 bytes, of characters that are written as they are),
    /// each with a time of the most digits for every state, is one message of 89 900
    /// bytes, far below what a frame may hold, and is read back whole.
    @Test func fullestStatusWithEveryTimeFitsItsFrame() throws {
        let entered: [RelayProgramStatus.State: Int] = [.idle: .max, .working: .max, .done: .max, .blocked: .max, .error: .max]
        let app = String(repeating: "a", count: 32)

        let records = (0..<256).map { index in
            let number = String(index)
            let id = number + String(repeating: "i", count: 128 - number.utf8.count)

            return RelayProgramStatus(id: id, state: .blocked, app: app, entered: entered)
        }

        let frames = SessionEvent.output(.programStatusChanged(records)).frames

        #expect(frames.count == 1)
        #expect(frames.first?.payload.count == 89_900)
        #expect(frames.first?.channel == WireChannel.control.rawValue)
        #expect((frames.first?.payload.count ?? .max) < WireFrame.maxPayload)
        #expect(try Self.events(after: frames).last == .output(.programStatusChanged(records)))
    }

    // MARK: What cannot be read

    private static func events(after frames: [WireFrame]) throws -> [SessionEvent] {
        try (SessionEvent.hello(.sample).frames + frames).events()
    }

    @Test func somethingBeforeTheHelloIsRefused() {
        #expect(throws: WireError.helloExpected) {
            try SessionEvent.output(.detached).frames.events()
        }

        #expect(throws: WireError.helloExpected) {
            try SessionEvent.output(.shellPrinted([65], read: 1)).frames.events()
        }

        #expect(throws: WireError.helloExpected) {
            try [controlFrame(#"{"type":"news"}"#)].events()
        }
    }

    @Test func secondHelloIsRefused() {
        #expect(throws: WireError.helloRepeated) {
            try Self.events(after: SessionEvent.hello(.sample).frames)
        }
    }

    @Test func messageThatIsNotJSONIsRefused() {
        #expect(throws: WireError.self) {
            try Self.events(after: [controlFrame(#"{"type":"detached""#)])
        }
    }

    @Test(arguments: ["failed_to_start", "painted", "title", "program_status", "alternate_screen"])
    func messageOfAKnownTypeWithoutItsBodyIsRefused(type: String) {
        #expect(throws: WireError.missingBody(type: type)) {
            try Self.events(after: [controlFrame(#"{"type":"\#(type)"}"#)])
        }
    }

    @Test func paintWhoseStepsDoNotTakeTheBytesThatCameIsRefused() {
        var frames = SessionEvent.output(.painted(.sample)).frames

        frames[0].payload.append(0)

        #expect(throws: WireError.paintMismatch(announced: 22, arrived: 23)) {
            try Self.events(after: frames)
        }

        #expect(throws: WireError.paintMismatch(announced: 22, arrived: 0)) {
            try Self.events(after: [frames[1]])
        }
    }

    @Test func stepThatTakesLessThanNothingIsRefused() {
        let json = #"{"paint":{"alternate_screen":false,"program_status":[],"steps":[{"bytes":-1,"cols":80,"rows":24}],"uncompared":[]},"type":"painted"}"#

        #expect(throws: WireError.self) {
            try Self.events(after: [controlFrame(json)])
        }
    }

    private static func painted(steps: String) -> WireFrame {
        controlFrame(#"{"paint":{"alternate_screen":false,"program_status":[],"steps":[\#(steps)],"uncompared":[]},"type":"painted"}"#)
    }

    /// Two steps that each take the largest number of bytes add up to no number.
    /// They are refused, as steps that take more than came.
    @Test func stepsWhoseBytesAddUpToNoNumberAreRefused() {
        let step = #"{"bytes":9223372036854775807,"cols":80,"rows":24}"#
        let bytes = WireFrame(.paint, payload: [1, 2, 3])

        #expect(throws: WireError.paintMismatch(announced: .max, arrived: 3)) {
            try Self.events(after: [bytes, Self.painted(steps: "\(step),\(step)")])
        }
    }

    /// The first step takes all there is, and the second still asks for more.
    @Test func stepThatTakesMoreThanIsLeftIsRefused() {
        let bytes = WireFrame(.paint, payload: [1, 2, 3])
        let steps = #"{"bytes":3,"cols":80,"rows":24},{"bytes":1,"cols":80,"rows":24}"#

        #expect(throws: WireError.paintMismatch(announced: 4, arrived: 3)) {
            try Self.events(after: [bytes, Self.painted(steps: steps)])
        }
    }

    /// A step's size becomes the size of the window's terminal.
    @Test(arguments: [(0, 24), (80, 0), (1_000_000_000, 24), (80, 65536), (-1, -1)])
    func stepWithASizeOutOfBoundsIsRefused(cols: Int, rows: Int) {
        let step = #"{"bytes":0,"cols":\#(cols),"rows":\#(rows)}"#

        #expect(throws: WireError.malformedMessage("a terminal of \(cols) by \(rows) cells is out of range")) {
            try Self.events(after: [Self.painted(steps: step)])
        }
    }

    /// A session that sends a paint's bytes without end is stopped at the most a
    /// paint may have, here ten bytes: ten are taken, and one more is not.
    @Test func paintOfMoreBytesThanAPaintMayHaveIsRefused() throws {
        let hello = SessionEvent.hello(.sample).frames
        let six = WireFrame(.paint, payload: [1, 2, 3, 4, 5, 6])
        let four = WireFrame(.paint, payload: [7, 8, 9, 10])
        let whole = Self.painted(steps: #"{"bytes":10,"cols":80,"rows":24}"#)

        guard case .output(.painted(let paint)) = try (hello + [six, four, whole]).events(maxPaint: 10).last else {
            Issue.record("A paint of exactly the most bytes was to be read")
            return
        }

        #expect(paint.steps.first?.bytes == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])

        #expect(throws: WireError.paintTooLarge(limit: 10)) {
            try (hello + [six, four, WireFrame(.paint, payload: [11])]).events(maxPaint: 10)
        }
    }

    @Test func mostBytesAPaintMayHaveIsFarMoreThanAnyPaint() {
        #expect(SessionEventDecoder.maxPaint == 268_435_456)
        #expect(WireError.paintTooLarge(limit: SessionEventDecoder.maxPaint).message == "a paint of more than 268435456 bytes")
    }

    /// Between a paint's bytes and its message nothing else may come: not output, not
    /// another message, and not a frame that would be skipped elsewhere.
    @Test(arguments: [
        WireFrame(.terminal, payload: [65]),
        WireFrame(.appText, payload: [65]),
        controlFrame(#"{"type":"detached"}"#),
        controlFrame(#"{"type":"news"}"#),
        WireFrame(channel: 9, kind: 0, payload: []),
        WireFrame(.control, kind: WireFrame.close, payload: []),
    ])
    func frameBetweenAPaintsBytesAndItsMessageIsRefused(frame: WireFrame) {
        let painted = SessionEvent.output(.painted(.sample)).frames

        #expect(throws: WireError.paintInterrupted) {
            try Self.events(after: [painted[0], frame, painted[1]])
        }
    }

    // MARK: What is skipped

    @Test func unknownTypeOfMessageIsSkipped() throws {
        #expect(try Self.events(after: [controlFrame(#"{"type":"bell","volume":3}"#)]) == [.hello(.sample)])
    }

    @Test func unknownKindOfFrameAndUnknownChannelAreSkipped() throws {
        let frames = [
            WireFrame(.terminal, kind: 3, payload: [80, 0, 24, 0]),
            WireFrame(channel: 12, kind: WireFrame.data, payload: [1, 2, 3]),
            WireFrame(.terminal, kind: WireFrame.credit, payload: [1, 0, 0, 0]),
        ]

        #expect(try Self.events(after: frames) == [.hello(.sample)])
    }

    // MARK: The end

    @Test func endWithAReasonThatCannotBeReadIsStillTheEnd() throws {
        let frames = [WireFrame(.control, kind: WireFrame.close, payload: Array("gone".utf8))]

        #expect(try Self.events(after: frames).last == .closed(WireClose(reason: "", message: "")))
    }

    @Test func endOverAnErrorNamesTheProtocolAndWhatWasWrong() {
        let close = WireClose(.malformedCredit(3))

        #expect(close.reason == "protocol")
        #expect(close.message == "a credit of 3 bytes is not a number of 4 bytes")
    }
}
