//
//  RelayAttachDifferentialTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A window's terminal that attaches anywhere in a stream against a terminal that read
/// everything.
///
/// A stream, made up at random of what programs print, long strings and characters of
/// several bytes among it, is read by a headless terminal without a window, cut at
/// random places. At one of them a window's terminal attaches: it reads its paint, or
/// the paint that comes where the sequence the headless terminal was in ended, and then
/// what is handed on after it. In the end it has to be where a terminal is that read
/// the whole stream: nothing was cut short, and nothing came twice.
///
/// The streams are the same in every run: each is made from its number.
///
/// Escape sequences are written with `\u{1B}` for `ESC` and `\u{07}` for `BEL`.
@Suite(.serialized)
struct RelayAttachDifferentialTests {
    /// SplitMix64: the same numbers for the same seed, on every machine.
    private struct Numbers: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15

            var mixed = state

            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB

            return mixed ^ (mixed >> 31)
        }
    }

    /// What the streams are made of. Each part is whole; the cuts fall anywhere.
    private static let parts: [String] = [
        "hello ", "word ", "日本 ", "👍 ", "é", "Übersicht ", "\r\n", "\r\n", "\t",
        String(repeating: "long ", count: 20),
        "\u{1B}[31m", "\u{1B}[1;4;92m", "\u{1B}[38;5;208m", "\u{1B}[48;2;40;40;90m", "\u{1B}[0m", "\u{1B}[0m",
        "\u{1B}[3;4H", "\u{1B}[H", "\u{1B}[2A", "\u{1B}[5C", "\u{1B}[2J", "\u{1B}[K",
        "\u{1B}[?25l", "\u{1B}[?25h", "\u{1B}[?2004h", "\u{1B}[?2004l",
        "\u{1B}]2;title\u{07}", "\u{1B}]2;Übersicht\u{07}", "\u{1B}]2;✓ done\u{1B}\\",

        // Strings longer than any question, which the splitter hands on before their
        // end and follows to it.
        "\u{1B}]52;c;" + String(repeating: "QUJD", count: 300) + "\u{07}",
        "\u{1B}]52;c;" + String(repeating: "QUJD", count: 300) + "\u{1B}\\",
        "\u{1B}]2;" + String(repeating: "Ü", count: 300) + "\u{07}",
        "\u{1B}]52;c;" + String(repeating: "QUJD", count: 300) + "\u{18}",
    ]

    private func stream(_ numbers: inout Numbers) -> [UInt8] {
        var bytes: [UInt8] = []

        for _ in 1...150 {
            bytes += Array((Self.parts.randomElement(using: &numbers) ?? "").utf8)
        }

        return bytes + Array("end".utf8)
    }

    @Test(arguments: 1...100 as ClosedRange<UInt64>)
    func windowThatAttachesAnywhereEndsUpWhereATerminalThatReadEverythingIs(seed: UInt64) throws {
        var numbers = Numbers(state: seed)
        let stream = stream(&numbers)
        var chunks: [ArraySlice<UInt8>] = []
        var rest = stream[...]

        while !rest.isEmpty {
            let chunk = rest.prefix(Int.random(in: 1...40, using: &numbers))

            chunks.append(chunk)
            rest = rest.dropFirst(chunk.count)
        }

        let attachAt = Int.random(in: 0...chunks.count, using: &numbers)
        let screen = RelayScreen()
        var paints: [RelayPaint] = []
        var forWindow: [UInt8] = []

        _ = screen.detach()

        for (index, chunk) in chunks.enumerated() {
            if index == attachAt {
                paints += screen.attach()
            }

            let (window, _) = screen.read(chunk)

            paints += screen.takePaintsWhereTheWaitEnded()
            forWindow += window
        }

        if attachAt == chunks.count {
            paints += screen.attach()
        }

        // The stream ends between sequences, where nothing is cut.
        paints += screen.endTheWaitToAttach()

        #expect(paints.count == 1)

        let paint = try #require(paints.first)
        let window = ViewlessTerminal.painted(with: paint)
        let whole = ViewlessTerminal(cols: paint.size.cols, rows: paint.size.rows)

        window.feed(forWindow)
        whole.feed(stream)

        #expect(window.fingerprint == whole.fingerprint, "attached at \(attachAt) of \(chunks.count)")
    }
}
