//
//  SwiftTermParserTests.swift
//  HangarTests
//

import SwiftTerm
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What SwiftTerm's parser does with the bytes that end a sequence, or do not. The
/// splitter has to agree with it on what one sequence is (`RelaySplitter+Verdict.swift`),
/// so a test that fails here after SwiftTerm was updated means the splitter has to be
/// looked at again.
///
/// A terminal of its own is asked each time, with nothing in between that could drop
/// an answer. `0x1B` is `ESC`, `0x18` `CAN`, `0x1A` `SUB`, `0x07` `BEL`, `0x9C` `ST` as
/// one byte and `0x9B` `CSI` as one byte.
struct SwiftTermParserTests {
    private static let status = Array("\u{1B}[0n".utf8)
    private static let background = Array("\u{1B}]11;rgb:0000/0000/0000\u{1B}\\".utf8)

    /// What a terminal sends back for the bytes.
    private func answers(to bytes: [UInt8]) -> [UInt8] {
        let host = RelayScreenHost()
        let terminal = Terminal(delegate: host)

        terminal.feed(byteArray: bytes)

        return host.takeSent()
    }

    private func answers(to text: String) -> [UInt8] {
        answers(to: Array(text.utf8))
    }

    // MARK: Control sequences

    @Test func cancelDoesNotEndAControlSequence() {
        #expect(answers(to: "\u{1B}[5\u{18}n") == Self.status)
    }

    @Test func substituteCancelsAControlSequence() {
        #expect(answers(to: "\u{1B}[5\u{1A}n").isEmpty)
    }

    @Test func escapeCutsAControlSequenceShort() {
        #expect(answers(to: "\u{1B}[6\u{1B}[5n") == Self.status)
    }

    @Test func eightBitIntroducerIsTextBetweenSequences() {
        #expect(answers(to: [0x9B, 0x35, 0x6E]).isEmpty)
    }

    // MARK: Commands

    @Test func commandThatEscapeCutsShortIsStillRead() {
        #expect(answers(to: "\u{1B}]11;?\u{1B}[5n") == Self.background + Self.status)
    }

    @Test(arguments: [0x18, 0x1A] as [UInt8])
    func cancelAndSubstituteCancelACommand(byte: UInt8) {
        #expect(answers(to: Array("\u{1B}]11;?".utf8) + [byte, 0x07]).isEmpty)
    }

    @Test func eightBitTerminatorEndsACommand() {
        #expect(answers(to: Array("\u{1B}]11;?".utf8) + [0x9C]) == Self.background)
    }

    // MARK: Device control strings

    @Test func eightBitTerminatorEndsAControlString() {
        #expect(!answers(to: Array("\u{1B}P+q544e".utf8) + [0x9C]).isEmpty)
    }

    @Test func substituteCancelsAControlString() {
        #expect(answers(to: "\u{1B}P+q544e\u{1A}\u{1B}\\").isEmpty)
    }
}
