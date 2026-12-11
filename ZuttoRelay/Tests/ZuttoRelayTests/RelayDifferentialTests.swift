//
//  RelayDifferentialTests.swift
//  ZuttoTests
//

import SwiftTerm
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The relay against a terminal that reads everything itself.
///
/// A stream of bytes, made up at random of what escape sequences are made of, is given
/// to the relay cut at random places. A terminal that stands in for the window reads
/// what the relay hands on. In the end that terminal has to be where one that read the
/// whole stream is, and the program has to have got the same answers, from the headless
/// terminal and the window's together, as from that one, in the same order. The stream
/// is read at one instant, as a program asks its questions at once.
///
/// The streams are the same in every run: each is made from its number.
struct RelayDifferentialTests {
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

    /// What the streams are made of: the bytes that start, end and cut sequences, what
    /// stands in them, whole questions and whole sequences that ask nothing, and text.
    /// Commands that set a color are among them, also with a question in the same
    /// command, which goes on to the window whole.
    ///
    /// Three things are left out, because SwiftTerm itself reads them differently
    /// depending on where the bytes it is given are cut, and the headless terminal is
    /// given them cut at other places than a terminal that reads the whole stream:
    ///
    /// - `c` on its own, so that no stream holds `ESC c`, a full reset, after which the
    ///   rest of the same read is read another way (`EscapeSequenceParser.swift` 1697 at
    ///   `6d86d9f`)
    /// - a byte from 0x80 on that is no part of a character, except inside a sequence
    /// - `DEL`, which takes a cell or none depending on what else is in its run of text
    private static let parts: [[UInt8]] = [
        [0x1B], [0x1B], [0x1B], [0x1B, 0x5B], [0x1B, 0x5D], [0x1B, 0x50], [0x1B, 0x5F], [0x1B, 0x5C],
        [0x07], [0x18], [0x1A], [0x0A], [0x0D],
    ] + [
        "[", "]", "P", "\\", "?", ";", ";", "0", "1", "2", "4", "5", "6", "8", "11", "52", "7501",
        "n", "p", "q", "t", "u", "m", "h", "l", "$", "+", ">", "=", "!", "(", "B", " ", "x", "é", "✓",
        "\u{1B}[c", "\u{1B}[6n", "\u{1B}[5n", "\u{1B}]11;?\u{07}", "\u{1B}]10;?\u{1B}\\", "\u{1B}[?u",
        "\u{1B}P+q544e\u{1B}\\", "\u{1B}P$qm\u{1B}\\", "\u{1B}[?2026$p", "\u{1B}[18t", "\u{1B}]7501;?\u{07}",
        "\u{1B}[31m", "\u{1B}[0m", "\u{1B}]2;title\u{07}", "\u{1B}[?1049h", "\u{1B}[?1049l", "\u{1B}[2J",
        "\u{1B}[?2048h", "\u{1B}[?1004h", "\u{1B}(B", "\u{1B}7", "\u{1B}8", "\u{1B}[3;4H", "hello ", "\r\n",
        "\u{1B}[5\u{18}n", "\u{1B}[6\nn", "\u{1B}]2;✓ done\u{07}",
        "\u{1B}]10;?;#0000ff\u{07}", "\u{1B}]4;1;?;2;#ff0000\u{1B}\\", "\u{1B}]11;#203040\u{07}", "\u{1B}]4;2;?\u{07}",
    ].map { Array($0.utf8) } + [
        // A sequence that an 8-bit control ends, or that has one in it.
        Array("\u{1B}]11;?".utf8) + [0x9C],
        Array("\u{1B}P+q544e".utf8) + [0x9C],
        Array("\u{1B}_x".utf8) + [0x9C],
        Array("\u{1B}[6".utf8) + [0x9B] + Array("5n".utf8),
    ]

    private func stream(_ numbers: inout Numbers) -> [UInt8] {
        var bytes: [UInt8] = []

        for _ in 1...300 {
            bytes += Self.parts.randomElement(using: &numbers) ?? []
        }

        // Whatever is still arriving in the end is cancelled, so nothing is kept back.
        return bytes + [0x1A] + Array("end".utf8)
    }

    /// What tells two terminals apart, as far as a program or a person can tell.
    private func state(of terminal: Terminal) -> [String] {
        let cursor = terminal.getCursorLocation()

        return [
            terminal.contentSnapshot(region: .all).ansiRepresentation(),
            "\(cursor.x),\(cursor.y)",
            String(describing: terminal.inputStateSnapshot()),
        ]
    }

    @Test(arguments: 1...60 as ClosedRange<UInt64>)
    func windowEndsUpWhereATerminalThatReadEverythingIs(seed: UInt64) {
        var numbers = Numbers(state: seed)
        let stream = stream(&numbers)

        // The relay reads the stream cut at random places.
        let screen = RelayScreen()
        let now = ContinuousClock.now
        var forWindow: [UInt8] = []
        var answers: [UInt8] = []
        var rest = stream[...]

        while !rest.isEmpty {
            let chunk = rest.prefix(Int.random(in: 1...40, using: &numbers))
            let (more, answered) = screen.read(chunk, at: now)

            rest = rest.dropFirst(chunk.count)
            forWindow += more
            answers += answered
        }

        // Each of the two terminals reads its bytes in one go, so that they differ only
        // by what the relay did, and not by where SwiftTerm happened to be given a cut.
        let windowHost = RelayScreenHost()
        let window = Terminal(delegate: windowHost)
        let wholeHost = RelayScreenHost()
        let whole = Terminal(delegate: wholeHost)

        window.feed(byteArray: forWindow)
        whole.feed(byteArray: stream)

        #expect(state(of: window) == state(of: whole))

        // The headless terminal answers before the window does: only what was asked
        // before the window owed anything.
        #expect(answers + windowHost.takeSent() == wholeHost.takeSent())
    }
}
