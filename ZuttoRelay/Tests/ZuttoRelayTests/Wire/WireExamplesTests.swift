//
//  WireExamplesTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The messages of the session protocol as they are written. Each text here is read
/// as the value beside it, and is what that value is written as, byte for byte: so
/// the reader and the writer cannot drift apart unnoticed.
struct WireExamplesTests {
    private static let hello = #"{"hello":{"emulator":"SwiftTerm+6d86d9f71f35:","features":["paint-2"],"min_version":1,"version":1},"type":"hello"}"#

    // MARK: Window to session

    private static let red = #"{"blue":0,"green":0,"red":52428}"#

    private static var colors: WindowColors {
        WindowColors(
            foreground: WindowColor(red8: 0xA0, green8: 0xB0, blue8: 0xC0),
            background: WindowColor(red8: 0x10, green8: 0x20, blue8: 0x30),
            palette: [WindowColor](repeating: WindowColor(red8: 0xCC, green8: 0, blue8: 0), count: 16)
        )
    }

    private static let restyledColors = #"{"colors":{"background":{"blue":12336,"green":8224,"red":4112},"foreground":{"blue":49344,"green":45232,"red":41120},"palette":["#
        + [String](repeating: red, count: 16).joined(separator: ",")
        + "]}"

    private static let restyle = restyledColors + #","type":"restyle"}"#
    private static let restyleWithCursor = restyledColors.replacingOccurrences(
        of: #""foreground""#,
        with: #""cursor":{"blue":0,"green":0,"red":65535},"foreground""#
    ) + #","type":"restyle"}"#

    private static var colorsWithCursor: WindowColors {
        var colors = colors

        colors.cursor = WindowColor(red8: 0xFF, green8: 0, blue8: 0)

        return colors
    }
    private static let restyleIfChanged = restyledColors + #","if_changed":true,"type":"restyle"}"#

    private static let helloKeepingOthers = #"{"hello":{"emulator":"SwiftTerm+6d86d9f71f35:","features":["paint-2"],"keep_others":true,"min_version":1,"version":1,"zutto":"6B1F0C2D-0000-4000-8000-000000000001"},"type":"hello"}"#

    private static let helloTakingPictures = #"{"hello":{"emulator":"SwiftTerm+6d86d9f71f35:","features":["paint-2"],"min_version":1,"picture_bytes":2097152,"version":1},"type":"hello"}"#

    private static let fromTheWindow: [(json: String, request: WindowRequest)] = [
        (hello, .hello(.sample)),
        (helloTakingPictures, .hello(.sample.taking(pictureBytes: 2 << 20))),
        (helloKeepingOthers, .hello(.sample.naming(zutto: "6B1F0C2D-0000-4000-8000-000000000001", keepingOthers: true))),
        (
            #"{"start":{"directory":"/Users/me","environment":["TERM=xterm-256color","LANG=en_US.UTF-8"],"executable":"/bin/zsh","name":"-zsh"},"type":"start"}"#,
            .start(.sample)
        ),
        (#"{"size":{"cell_height":36,"cell_width":16,"cols":120,"rows":40},"type":"resize"}"#, .resize(.sample)),
        (restyle, .restyle(colors)),
        // A watcher's too, Zutto Agent's, which a session takes only while no window
        // is there (`WireFeature.watch`).
        (restyleIfChanged, .restyle(colors, ifChanged: true)),
        (restyleWithCursor, .restyle(colorsWithCursor)),
        (#"{"type":"attach"}"#, .attach),
        (#"{"type":"detach"}"#, .detach),
        (#"{"type":"clear_program_status"}"#, .clearProgramStatus),
        (#"{"type":"terminate"}"#, .terminate),
    ]

    @Test(arguments: fromTheWindow.indices)
    func messageOfTheWindowIsReadAndWrittenAsDocumented(index: Int) throws {
        let (json, request) = Self.fromTheWindow[index]

        #expect(try WindowRequest.decode(controlFrame(json)) == request)
        #expect(request.frames.map { String(decoding: $0.payload, as: UTF8.self) } == [json])
        #expect(request.frames.map(\.channel) == [0])
        #expect(request.frames.map(\.kind) == [WireFrame.data])
    }

    // MARK: Session to window

    private static var paint: RelayPaint {
        var fingerprint = ViewlessTerminal().fingerprint

        fingerprint.screen = 0x8F3A_1C02_77E4_5B19
        fingerprint.alternateScreen = nil
        fingerprint.cursor = 0x0000_0000_0000_002A
        fingerprint.modes = 0xFFFF_FFFF_FFFF_FFFF
        fingerprint.colors = 0x1234_5678_9ABC_DEF0

        return RelayPaint(
            steps: [RelayPaintStep(cols: 120, rows: 40, bytes: Array("hello".utf8))],
            title: "~/work",
            programStatus: [RelayProgramStatus(id: "", state: .working, app: "claude")],
            isShowingAlternateScreen: false,
            fingerprint: fingerprint,
            uncompared: []
        )
    }

    private static let painted = #"{"paint":{"alternate_screen":false,"fingerprint":{"colors":"123456789abcdef0","cursor":"000000000000002a","modes":"ffffffffffffffff","screen":"8f3a1c0277e45b19"},"program_status":[{"app":"claude","id":"","state":"working"}],"steps":[{"bytes":5,"cols":120,"rows":40}],"title":"~/work","uncompared":[]},"type":"painted"}"#

    private static let fromTheSession: [(json: String, output: RelayOutput)] = [
        (#"{"processes":{"foreground":4400,"shell":4321},"type":"processes"}"#, .processesChanged(ShellProcesses(shell: 4321, foreground: 4400))),
        (#"{"type":"processes"}"#, .processesChanged(nil)),
        (#"{"reason":"forkFailed(35)","type":"failed_to_start"}"#, .shellFailedToStart("forkFailed(35)")),
        (#"{"code":0,"type":"exited"}"#, .shellExited(code: 0)),
        (#"{"type":"exited"}"#, .shellExited(code: nil)),
        (#"{"type":"detached"}"#, .detached),
        (#"{"title":"~/work","type":"title"}"#, .titleChanged("~/work")),
        (
            #"{"program_status":[{"app":"claude","id":"","state":"blocked"},{"id":"task/1","state":"done"}],"type":"program_status"}"#,
            .programStatusChanged([
                RelayProgramStatus(id: "", state: .blocked, app: "claude"),
                RelayProgramStatus(id: "task/1", state: .done, app: nil),
            ])
        ),
        (#"{"program_status":[],"type":"program_status"}"#, .programStatusChanged([])),
        // As a watcher is told it: when each state of a record last began, in
        // milliseconds since 1970, left out of a record that has no time.
        (
            #"{"program_status":[{"app":"claude","entered":{"done":1798113600000,"idle":1798113900000,"working":1798113000000},"id":"","state":"idle"},{"id":"task/1","state":"done"}],"type":"program_status"}"#,
            .programStatusChanged([
                RelayProgramStatus(
                    id: "",
                    state: .idle,
                    app: "claude",
                    entered: [.working: 1_798_113_000_000, .done: 1_798_113_600_000, .idle: 1_798_113_900_000]
                ),
                RelayProgramStatus(id: "task/1", state: .done, app: nil),
            ])
        ),
        (#"{"active":true,"type":"alternate_screen"}"#, .alternateScreenChanged(true)),
        (#"{"type":"directory_reported"}"#, .directoryReported),
    ]

    @Test(arguments: fromTheSession.indices)
    func messageOfTheSessionIsReadAndWrittenAsDocumented(index: Int) throws {
        let (json, output) = Self.fromTheSession[index]
        let frames = [controlFrame(Self.hello), controlFrame(json)]

        #expect(try frames.events() == [.hello(.sample), .output(output)])
        #expect(SessionEvent.output(output).frames == [controlFrame(json)])
    }

    /// Told to a watcher only: which Zutto's window is there now, empty for none.
    @Test(arguments: ["", "6B1F0C2D-0000-4000-8000-000000000001"])
    func windowMessageIsReadAndWrittenAsDocumented(zutto: String) throws {
        let json = #"{"type":"window","zutto":"\#(zutto)"}"#

        #expect(try [controlFrame(Self.hello), controlFrame(json)].events() == [.hello(.sample), .window(zutto)])
        #expect(SessionEvent.window(zutto).frames == [controlFrame(json)])
    }

    /// A window that names no Zutto and takes no pictures says none of these keys, as
    /// before; a `hello` with a key a side does not know is read all the same, as an
    /// older session reads one that keeps others' windows.
    @Test func helloWithoutAZuttoIsAsBeforeAndAnUnknownKeyIsSkipped() throws {
        let plain = String(decoding: WireJSON.encode(WireHello.current), as: UTF8.self)
        let newer = #"{"emulator":"","zutto":"H","keep_others":true,"min_version":1,"stays_put":2,"version":1}"#

        #expect(!plain.contains("zutto") && !plain.contains("keep_others") && !plain.contains("picture_bytes"))
        #expect(try WireJSON.decode(WireHello.self, from: Array(newer.utf8)).keepsOthers == true)
    }

    @Test func helloOfTheSessionIsTheSameMessageAsTheWindows() {
        #expect(SessionEvent.hello(.sample).frames == [controlFrame(Self.hello)])
    }

    /// The paint's bytes come ahead of its message, on their own channel.
    @Test func paintIsReadAndWrittenAsDocumented() throws {
        let frames = [controlFrame(Self.hello), WireFrame(.paint, payload: Array("hello".utf8)), controlFrame(Self.painted)]

        #expect(try frames.events() == [.hello(.sample), .output(.painted(Self.paint))])
        #expect(SessionEvent.output(.painted(Self.paint)).frames == Array(frames.dropFirst()))
    }

    @Test func endOfTheSessionIsReadAndWrittenAsDocumented() throws {
        let json = #"{"message":"the session speaks versions 1 to 1, the window 2 to 3","reason":"version"}"#
        let frame = WireFrame(.control, kind: WireFrame.close, payload: Array(json.utf8))
        let window = WireHello(version: 3, minVersion: 2, features: [], emulator: "SwiftTerm+6d86d9f71f35:")
        let close = WireClose.versionMismatch(session: .sample, window: window)

        #expect(try [controlFrame(Self.hello), frame].events().last == .closed(close))
        #expect(SessionEvent.closed(close).frames == [frame])
    }

    /// The reasons a session ends a connection for, by the names they travel under.
    @Test(arguments: [
        (#"{"message":"another window connected to the session","reason":"replaced"}"#, WireClose.replacedByAnotherWindow),
        (#"{"message":"the session was told to end","reason":"terminated"}"#, WireClose.sessionTerminated),
        (#"{"message":"a hello came a second time","reason":"protocol"}"#, WireClose(.helloRepeated)),
    ])
    func reasonASessionEndsAConnectionForIsReadAndWrittenAsDocumented(json: String, close: WireClose) throws {
        let frame = WireFrame(.control, kind: WireFrame.close, payload: Array(json.utf8))

        #expect(try [controlFrame(Self.hello), frame].events().last == .closed(close))
        #expect(SessionEvent.closed(close).frames == [frame])
    }

    /// A window that names no `if_changed` has its colors taken every time, as an
    /// older window's are.
    @Test func restyleWithoutTheFieldIsTakenEveryTime() throws {
        #expect(try WindowRequest.decode(controlFrame(Self.restyle)) == .restyle(Self.colors, ifChanged: false))
        #expect(try WindowRequest.decode(controlFrame(Self.restyledColors + #","if_changed":false,"type":"restyle"}"#))
            == .restyle(Self.colors, ifChanged: false))
    }

    /// A window from before the cursor's color was told leaves it out: the session
    /// answers with the foreground then, as that window does. A session from before it
    /// skips the field, as any it does not know, and answers so too.
    @Test func restyleWithoutTheCursorHasNone() throws {
        #expect(try WindowRequest.decode(controlFrame(Self.restyle)) == .restyle(Self.colors))
        #expect(Self.colors.cursor == nil)
    }

    /// The frames that are not JSON.
    @Test func bytesTravelOnTheChannelsTheDocNames() {
        #expect(WindowRequest.write([0x6C]).frames.map(\.encoded) == [[1, 0, 0, 0, 0, 1, 0, 0, 0, 0x6C]])
        #expect(WindowRequest.show([0x21]).frames.map(\.encoded) == [[3, 0, 0, 0, 0, 1, 0, 0, 0, 0x21]])
        #expect(WindowRequest.giveBack(4096).frames.map(\.encoded) == [[1, 0, 0, 0, 1, 4, 0, 0, 0, 0x00, 0x10, 0, 0]])
        #expect(WindowRequest.close.frames.map(\.encoded) == [[0, 0, 0, 0, 2, 0, 0, 0, 0]])
        #expect(SessionEvent.output(.shellPrinted([0x61], read: 1)).frames.map(\.encoded) == [[1, 0, 0, 0, 0, 1, 0, 0, 0, 0x61]])
        #expect(SessionEvent.output(.appPrinted([0x21])).frames.map(\.encoded) == [[3, 0, 0, 0, 0, 1, 0, 0, 0, 0x21]])
    }
}
