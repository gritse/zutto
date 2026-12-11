//
//  RelayPaintDifferentialTests.swift
//  ZuttoTests
//

import Foundation
import SwiftTerm
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The paint against a terminal that read everything.
///
/// A stream, made up at random of what programs print, is cut in two at a random place.
/// One terminal reads the first part and is painted into a fresh one, as a tab's
/// headless terminal is into a window's on Reattach. Then both read the second part. In
/// the end the fresh terminal has to be where a third one is that read the stream and
/// was never painted, and so has the one the paint was taken from: taking a paint must
/// not disturb it.
///
/// The streams are the same in every run: each is made from its number. They are read
/// one after another: each keeps a processor busy, and all at once they would hold up
/// the tests that wait for something to happen in time.
///
/// Escape sequences are written with `\u{1B}` for `ESC` and `\u{07}` for `BEL`.
@Suite(.serialized)
struct RelayPaintDifferentialTests {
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

    /// What the streams are made of. Each part is whole: a stream is cut between two.
    private static let parts: [String] = [
        // Text: plain, wide, and longer than the terminal is wide.
        "hello ", "word ", "日本 ", "👍 ", "é", "\r\n", "\r\n", "\n", "\r", "\t", "\u{08}",
        String(repeating: "long ", count: 20), String(repeating: "x", count: 40),

        // The pen: the 16 colors, the 256, true color, and styles.
        "\u{1B}[31m", "\u{1B}[1;4;92m", "\u{1B}[38;5;208m", "\u{1B}[48;5;17m", "\u{1B}[38;2;10;200;30m",
        "\u{1B}[48;2;40;40;90m", "\u{1B}[7m", "\u{1B}[3;9m", "\u{1B}[4:3;58;5;196m", "\u{1B}[0m", "\u{1B}[0m",

        // Moving and erasing.
        "\u{1B}[3;4H", "\u{1B}[10;30H", "\u{1B}[H", "\u{1B}[2A", "\u{1B}[3B", "\u{1B}[5C", "\u{1B}[2D",
        "\u{1B}[2J", "\u{1B}[K", "\u{1B}[1J", "\u{1B}[2X", "\u{1B}[3@", "\u{1B}[2P", "\u{1B}[L", "\u{1B}[M",
        "\u{1B}M", "\u{1B}D",

        // The scroll region, and where the cursor's place counts from.
        "\u{1B}[3;10r", "\u{1B}[r", "\u{1B}[?6h", "\u{1B}[?6l",

        // Character sets: the DEC graphics and the British set in G0 to G3, and the
        // letters the graphics draw lines with. Tab stops. No shifts: after `DECRC`
        // brought back a set that is not the one invoked, the paint designates the set
        // in use to the one invoked, which only a shift tells apart (`samePlace`; with
        // SO, SI, LS2 and LS3 in the stream about 4 streams in 1500 differ so).
        "\u{1B}(0", "\u{1B}(B", "\u{1B})0", "\u{1B}*A", "\u{1B}+0",
        "lqqk ", "\u{1B}H", "\u{1B}[g", "\u{1B}[3g",

        // Left and right margins, and protected characters.
        "\u{1B}[?69h", "\u{1B}[5;30s", "\u{1B}[?69l", "\u{1B}[1\"q", "\u{1B}[0\"q",

        // Modes.
        "\u{1B}[?25l", "\u{1B}[?25h", "\u{1B}[?2004h", "\u{1B}[?2004l", "\u{1B}[?1000h", "\u{1B}[?1000l",
        "\u{1B}[?1002h", "\u{1B}[?1006h", "\u{1B}[?1006l", "\u{1B}[?1h", "\u{1B}[?1l", "\u{1B}[?7l", "\u{1B}[?7h",
        "\u{1B}[4h", "\u{1B}[4l", "\u{1B}[?1004h", "\u{1B}[?1004l", "\u{1B}=", "\u{1B}>", "\u{1B}[?12h",

        // The cursor's shape.
        "\u{1B}[4 q", "\u{1B}[6 q", "\u{1B}[0 q",

        // Colors a program sets.
        "\u{1B}]4;1;#cc0000\u{07}", "\u{1B}]4;200;#102030\u{07}", "\u{1B}]10;#a0b0c0\u{07}", "\u{1B}]11;#102030\u{07}",
        "\u{1B}]12;#ff8800\u{07}",

        // What the terminal learns.
        "\u{1B}]2;title\u{07}", "\u{1B}]2;✓ done\u{07}", "\u{1B}]7;file://host/tmp\u{07}",
        "\u{1B}]7501;state=working:app=test\u{07}", "\u{1B}]7501;state=blocked:kind=question:app=test\u{07}",
        "\u{1B}]7501;id=task:state=working:progress=40\u{07}", "\u{1B}]7501;state=clear\u{07}",
    ]

    /// What changes what each screen keeps of its own, which the paint carries over as
    /// SwiftTerm keeps it (`TerminalRestorableState`): switching screens, saving and
    /// restoring the cursor, and pushing and popping kitty keyboard flags.
    ///
    /// A resize under a full-screen program is not among them: the screen behind it
    /// keeps its size until the program leaves, and is painted at the new one, which the
    /// paint says (`uncompared`), so its rows, margins and saved cursor can end up
    /// elsewhere than in a terminal that read everything (about 1 stream in 20).
    private static let screenParts: [String] = [
        "\u{1B}[?1049h", "\u{1B}[?1049l", "\u{1B}[?1047h", "\u{1B}[?1047l", "\u{1B}[?47h", "\u{1B}[?47l",
        "\u{1B}[?1048h", "\u{1B}[?1048l", "\u{1B}7", "\u{1B}8",
        "\u{1B}[>1u", "\u{1B}[>5u", "\u{1B}[=2;1u", "\u{1B}[<u", "\u{1B}[<2u",
    ]

    /// Gives a terminal parts of a stream to read.
    private func feed(_ terminal: ViewlessTerminal, _ parts: ArraySlice<String>) {
        terminal.feed(parts.joined())
    }

    /// The parts of a stream, in order.
    private func stream(_ numbers: inout Numbers) -> [String] {
        var parts: [String] = []

        for _ in 1...250 {
            // One part in ten is one that changes what a screen keeps.
            if Int.random(in: 0..<10, using: &numbers) == 0 {
                parts.append(Self.screenParts.randomElement(using: &numbers) ?? "")
            } else {
                parts.append(Self.parts.randomElement(using: &numbers) ?? "")
            }
        }

        return parts + ["end"]
    }

    @Test(arguments: 1...150 as ClosedRange<UInt64>)
    func paintedTerminalEndsUpWhereATerminalThatReadEverythingIs(seed: UInt64) {
        var numbers = Numbers(state: seed)
        let parts = stream(&numbers)
        let cut = Int.random(in: 0...parts.count, using: &numbers)
        let first = parts[..<cut]
        let rest = parts[cut...]

        // The tab's headless terminal: it is painted from between the two parts.
        let source = ViewlessTerminal()

        feed(source, first)

        let fresh = ViewlessTerminal.painted(with: source.paint())

        feed(source, rest)
        feed(fresh, rest)

        // A terminal nobody painted from. It reads the two parts as the others did, so
        // that they differ only by the paint, and not by where SwiftTerm was given a cut.
        let whole = ViewlessTerminal()

        feed(whole, first)
        feed(whole, rest)

        let comment: Comment = "seed \(seed), cut before part \(cut), after \(String(reflecting: parts.prefix(cut).suffix(6).joined()))"

        #expect(samePlace(fresh, whole), comment)

        if !samePlace(fresh, whole) {
            Issue.record("\(firstDifference(parts: parts, cut: cut))")
        }

        // Taking the paint left the terminal it was taken from as it was.
        #expect(source.differences(from: whole).isEmpty, comment)
    }

    /// Whether two terminals are where each other is, but for which set is designated
    /// to the one invoked when `DECRC` brought back another set than that: a stream that
    /// never shifts cannot tell.
    private func samePlace(_ fresh: ViewlessTerminal, _ whole: ViewlessTerminal) -> Bool {
        let differences = fresh.differences(from: whole)

        guard differences.count == 1, differences[0].hasPrefix("restorable state") else {
            return differences.isEmpty
        }

        return Self.inUse(fresh.terminal.restorableState()) == Self.inUse(whole.terminal.restorableState())
    }

    /// The state with the set in use designated to the one invoked.
    private static func inUse(_ state: TerminalRestorableState) -> TerminalRestorableState {
        var state = state

        state.characterSets.designations[state.characterSets.invoked] = state.characterSets.active

        return state
    }

    /// Where a painted terminal and one that read everything first differ, for a
    /// stream that ends with them apart: the part after which they do, and in what.
    private func firstDifference(parts: [String], cut: Int) -> String {
        let source = ViewlessTerminal()
        let whole = ViewlessTerminal()

        feed(source, parts[..<cut])
        feed(whole, parts[..<cut])

        let fresh = ViewlessTerminal.painted(with: source.paint())

        for (index, part) in parts.enumerated().dropFirst(cut) {
            feed(fresh, [part])
            feed(whole, [part])

            let differences = samePlace(fresh, whole) ? [] : fresh.differences(from: whole)

            if !differences.isEmpty {
                let before = String(reflecting: parts[max(cut - 12, 0)..<cut].joined())
                let since = String(reflecting: parts[cut...index].joined())

                return "FIRST after part \(index) \(String(reflecting: part)); before the cut \(before); since \(since): \(differences)"
            }
        }

        return "FIRST never, part by part"
    }

    /// Right after the paint, with nothing read since, the fresh terminal is where the
    /// paint says the headless one was.
    @Test(arguments: 1...40 as ClosedRange<UInt64>)
    func fingerprintOfThePaintIsTheOneOfThePaintedTerminal(seed: UInt64) throws {
        var numbers = Numbers(state: seed &+ 1000)
        let source = ViewlessTerminal()

        feed(source, stream(&numbers)[...])

        let paint = source.paint()
        let fresh = ViewlessTerminal.painted(with: paint)

        #expect(try fresh.fingerprint.differences(from: #require(paint.fingerprint)).isEmpty, "seed \(seed)")
        #expect(source.fingerprint == paint.fingerprint, "seed \(seed)")
    }
}
