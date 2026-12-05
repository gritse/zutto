//
//  RelayPaintRecordedTests.swift
//  HangarTests
//

import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The paint with real programs: what a shell with a colored prompt, `less`, `vim` and
/// Claude Code printed (`RecordedStreams`) goes through a relay's screen, and at places spread
/// evenly over the recording a fresh terminal is painted, as a window's is on Reattach.
/// Right after its paint it has to be where the headless terminal is, and still be
/// there after both read on to the next place.
///
/// The recordings are cut wherever a place falls, also inside an escape sequence or a
/// character: the screen keeps a sequence back until it is whole, as it does in the app.
@Suite(.serialized)
struct RelayPaintRecordedTests {
    /// How many places a fresh terminal is painted at, in each recording.
    private static let places = 48

    @Test(arguments: [
        ("prompt", RecordedStreams.prompt),
        ("less", RecordedStreams.less),
        ("vim", RecordedStreams.vim),
        ("Claude Code", RecordedStreams.claudeCode),
    ])
    func paintedTerminalIsWhereTheHeadlessOneIsAndStaysThere(name: String, stream: [UInt8]) {
        #expect(stream.count > 1000)

        for place in 1..<Self.places {
            let cut = stream.count * place / Self.places
            let next = stream.count * (place + 1) / Self.places

            let screen = RelayScreen()

            screen.resize(to: TerminalSize(cols: 80, rows: 24, cellWidth: 8, cellHeight: 16))
            _ = screen.read(stream[..<cut])

            let headless = ViewlessTerminal(of: screen)
            let fresh = ViewlessTerminal.painted(with: screen.paint())

            #expect(fresh.differences(from: headless).isEmpty, "\(name), painted after byte \(cut)")

            let (window, _) = screen.read(stream[cut..<next])

            fresh.feed(window)

            // Neither may be between sequences here, so they are not asked anything.
            //
            // The title is left out. A terminal keeps a stack of titles (`CSI 22 t` and
            // `CSI 23 t`), which cannot be read and is not in the paint: `vim` saves the
            // title when it starts and puts it back when it ends, and a terminal that
            // was painted in between has none to put back. The app takes a tab's title
            // from the headless terminal, which has.
            let differences = fresh.differences(from: headless, asking: false).filter { !$0.hasPrefix("title") }

            #expect(differences.isEmpty, "\(name), painted after byte \(cut), read on to \(next)")
        }
    }
}
