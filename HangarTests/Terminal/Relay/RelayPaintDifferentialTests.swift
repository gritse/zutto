//
//  RelayPaintDifferentialTests.swift
//  HangarTests
//

import Foundation
import SwiftTerm
import Testing
@testable import Hangar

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

    /// What a stream may hold only where the paint can carry it over. Each stands for a
    /// loss that is known, and written down in `docs/server-research.md`, section 12.3:
    ///
    /// - The kitty keyboard flags are kept in a stack for each screen, and only the
    ///   flags in force on the screen that is shown can be read. So a stream pushes
    ///   once, on the normal screen, pops what it pushed, and does not change screens
    ///   in between.
    /// - Of the screen that is not shown, only the rows and the cursor can be read: not
    ///   its margins, and not the pen and the modes its saved cursor was saved with. So
    ///   a stream takes the scroll region, the origin mode and the pen back before it
    ///   changes screens, and on the alternate screen it restores a cursor only after
    ///   it saved one there.
    /// - Of the saved cursor of the screen that is shown, the place and the pen can be
    ///   read, and not the origin mode it was saved with. So a stream takes the origin
    ///   mode back before it saves the cursor.
    private enum Guarded: CaseIterable {
        case enterAlternateScreen, leaveAlternateScreen, pushKeyboardFlags, popKeyboardFlags, saveCursor, restoreCursor
    }

    /// What a stream so far has done that decides what it may do next.
    private struct Progress {
        var isAlternate = false
        var hasPushed = false

        /// Whether the saved cursor of the screen that is shown is one a paint carries.
        var canRestoreCursor = true
    }

    private func bytes(of guarded: Guarded, _ progress: inout Progress) -> String {
        switch guarded {
        case .enterAlternateScreen where !progress.isAlternate && !progress.hasPushed:
            progress.isAlternate = true
            progress.canRestoreCursor = false

            return "\u{1B}[r\u{1B}[?6l\u{1B}[0m\u{1B}[?1049h"

        case .leaveAlternateScreen where progress.isAlternate:
            progress.isAlternate = false
            progress.canRestoreCursor = true

            return "\u{1B}[r\u{1B}[?6l\u{1B}[?1049l"

        case .saveCursor:
            progress.canRestoreCursor = true

            return "\u{1B}[?6l\u{1B}7"

        case .restoreCursor where progress.canRestoreCursor:
            return "\u{1B}8"

        case .pushKeyboardFlags where !progress.isAlternate && !progress.hasPushed:
            progress.hasPushed = true

            return "\u{1B}[>1u"

        case .popKeyboardFlags where !progress.isAlternate && progress.hasPushed:
            progress.hasPushed = false

            return "\u{1B}[<u"

        default:
            return ""
        }
    }

    /// The parts of a stream, in order.
    private func stream(_ numbers: inout Numbers) -> [String] {
        var parts: [String] = []
        var progress = Progress()

        for _ in 1...250 {
            // One part in ten is one of the guarded ones.
            if Int.random(in: 0..<10, using: &numbers) == 0, let guarded = Guarded.allCases.randomElement(using: &numbers) {
                parts.append(bytes(of: guarded, &progress))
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
        let first = parts[..<cut].joined()
        let rest = parts[cut...].joined()

        // The tab's headless terminal: it is painted from between the two parts.
        let source = HeadlessTerminal()

        source.feed(first)

        let fresh = HeadlessTerminal.painted(with: source.paint())

        source.feed(rest)
        fresh.feed(rest)

        // A terminal nobody painted from. It reads the two parts as the others did, so
        // that they differ only by the paint, and not by where SwiftTerm was given a cut.
        let whole = HeadlessTerminal()

        whole.feed(first)
        whole.feed(rest)

        let comment: Comment = "seed \(seed), cut before part \(cut), after \(String(reflecting: parts.prefix(cut).suffix(6).joined()))"

        #expect(differences(between: fresh, and: whole).isEmpty, comment)

        if !differences(between: fresh, and: whole).isEmpty {
            Issue.record("\(firstDifference(parts: parts, cut: cut))")
        }

        // Taking the paint left the terminal it was taken from as it was.
        #expect(differences(between: source, and: whole).isEmpty, comment)
    }

    /// Where a painted terminal and one that read everything first differ, for a
    /// stream that ends with them apart: the part after which they do, and in what.
    private func firstDifference(parts: [String], cut: Int) -> String {
        let source = HeadlessTerminal()
        let whole = HeadlessTerminal()

        source.feed(parts[..<cut].joined())
        whole.feed(parts[..<cut].joined())

        let fresh = HeadlessTerminal.painted(with: source.paint())

        for (index, part) in parts.enumerated().dropFirst(cut) {
            fresh.feed(part)
            whole.feed(part)

            let differences = differences(between: fresh, and: whole)

            if !differences.isEmpty {
                let before = String(reflecting: parts[max(cut - 12, 0)..<cut].joined())
                let since = String(reflecting: parts[cut...index].joined())

                return "FIRST after part \(index) \(String(reflecting: part)); before the cut \(before); since \(since): \(differences)"
            }
        }

        return "FIRST never, part by part"
    }

    /// What two terminals differ in, each with the place where they first do.
    private func differences(between one: HeadlessTerminal, and other: HeadlessTerminal) -> [String] {
        let compared: [(String, String, String)] = [
            ("screen", one.screen, other.screen),
            ("alternate screen", one.alternateScreen, other.alternateScreen),
            ("cursor", one.cursor, other.cursor),
            ("input state", one.inputState, other.inputState),
            ("answers", one.answers, other.answers),
            ("title", one.host.title ?? "-", other.host.title ?? "-"),
            ("status", String(describing: one.host.programStatus), String(describing: other.host.programStatus)),
            ("directory", one.terminal.hostCurrentDirectory ?? "-", other.terminal.hostCurrentDirectory ?? "-"),
            ("colors", "\(one.fingerprint.colors)", "\(other.fingerprint.colors)"),
        ]

        return compared.compactMap { name, mine, theirs in
            guard mine != theirs else {
                return nil
            }

            let shared = mine.commonPrefix(with: theirs).count
            let start = max(shared - 30, 0)

            func excerpt(_ text: String) -> String {
                String(reflecting: String(text.dropFirst(start).prefix(90)))
            }

            return "\(name) at \(shared): \(excerpt(mine)) and not \(excerpt(theirs))"
        }
    }

    /// Right after the paint, with nothing read since, the fresh terminal is where the
    /// paint says the headless one was.
    @Test(arguments: 1...40 as ClosedRange<UInt64>)
    func fingerprintOfThePaintIsTheOneOfThePaintedTerminal(seed: UInt64) {
        var numbers = Numbers(state: seed &+ 1000)
        let source = HeadlessTerminal()

        source.feed(stream(&numbers).joined())

        let paint = source.paint()
        let fresh = HeadlessTerminal.painted(with: paint)

        #expect(fresh.fingerprint.differences(from: paint.fingerprint).isEmpty, "seed \(seed)")
        #expect(source.fingerprint == paint.fingerprint, "seed \(seed)")
    }
}
