//
//  RelaySplitterTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Escape sequences are written with `\u{1B}` for `ESC` and `\u{07}` for `BEL`.
struct RelaySplitterTests {
    /// Splits the text in one go.
    private func split(_ text: String) -> [RelayPiece] {
        var splitter = RelaySplitter()

        return splitter.split(Array(text.utf8)[...])
    }

    /// Splits the text a byte at a time, as it arrives at worst, and joins what comes
    /// out: bytes that ask nothing come as one piece again.
    private func splitBytewise(_ text: String) -> [RelayPiece] {
        var splitter = RelaySplitter()
        var pieces: [RelayPiece] = []

        for byte in text.utf8 {
            for piece in splitter.split([byte][...]) {
                if case .output(let more) = piece, case .output(let bytes) = pieces.last {
                    pieces[pieces.count - 1] = .output(bytes + more)
                } else {
                    pieces.append(piece)
                }
            }
        }

        return pieces
    }

    /// Splits bytes that are no text, in one go.
    private func split(bytes: [UInt8]) -> [RelayPiece] {
        var splitter = RelaySplitter()

        return splitter.split(bytes[...])
    }

    private func output(_ text: String) -> RelayPiece {
        .output(Array(text.utf8))
    }

    private func question(_ text: String) -> RelayPiece {
        .question(Array(text.utf8))
    }

    // MARK: What asks nothing

    @Test func textComesAsOnePiece() {
        #expect(split("hello\r\n") == [output("hello\r\n")])
    }

    @Test func nothingComesOfNothing() {
        #expect(split("").isEmpty)
    }

    @Test func sequencesThatAskNothingStayInTheText() {
        let text = "hi \u{1B}[31mred\u{1B}[0m \u{1B}[2J\u{1B}[H\u{1B}7\u{1B}8 end"

        #expect(split(text) == [output(text)])
    }

    @Test func titleWithoutAQuestionMarkAsksNothing() {
        let text = "\u{1B}]2;title\u{07}"

        #expect(split(text) == [output(text)])
    }

    @Test func imageAsksNothing() {
        let text = "a\u{1B}_Gi=31,s=1,v=1,a=q,t=d,f=24;AAAA\u{1B}\\b"

        #expect(split(text) == [output(text)])
    }

    @Test func stringThatIsNoRequestAsksNothing() {
        let text = "\u{1B}Ptmux;hello?\u{1B}\\"

        #expect(split(text) == [output(text)])
    }

    // MARK: What may be a question

    @Test(arguments: ["c", "n", "p", "q", "t", "u"])
    func controlSequenceWithAnAskingFinalByteMayBeAQuestion(final: String) {
        let sequence = "\u{1B}[>0\(final)"

        #expect(split(sequence) == [question(sequence)])
    }

    @Test(arguments: ["m", "h", "l", "H", "J", "r", "S", "y"])
    func controlSequenceWithAnotherFinalByteAsksNothing(final: String) {
        let sequence = "\u{1B}[?1\(final)"

        #expect(split(sequence) == [output(sequence)])
    }

    @Test(arguments: ["\u{07}", "\u{1B}\\"])
    func commandWithAQuestionMarkMayBeAQuestion(terminator: String) {
        let sequence = "\u{1B}]11;?\(terminator)"

        #expect(split(sequence) == [question(sequence)])
    }

    @Test(arguments: ["$q q", "+q544e"])
    func requestStringMayBeAQuestion(body: String) {
        let sequence = "\u{1B}P\(body)\u{1B}\\"

        #expect(split(sequence) == [question(sequence)])
    }

    /// A color command that sets one color and asks for another goes on with the rest:
    /// the window is to get the setting, and answers the question.
    @Test(arguments: ["\u{1B}]10;?;#0000ff\u{07}", "\u{1B}]4;1;?;2;#ff0000\u{07}", "\u{1B}]12;#00ff00;?\u{1B}\\"])
    func colorCommandThatAlsoSetsAsksNothing(text: String) {
        #expect(split(text) == [output(text)])
    }

    @Test(arguments: ["\u{1B}]10;?;?\u{07}", "\u{1B}]4;1;?;2;?\u{07}", "\u{1B}]4;1;?\u{07}", "\u{1B}]52;c;?\u{07}"])
    func colorCommandThatOnlyAsksIsAQuestion(text: String) {
        #expect(split(text) == [question(text)])
    }

    @Test func questionsComeOnTheirOwnBetweenTheText() {
        let pieces = split("a\u{1B}[c\u{1B}[6nb\u{1B}]11;?\u{07}")

        #expect(pieces == [
            output("a"),
            question("\u{1B}[c"),
            question("\u{1B}[6n"),
            output("b"),
            question("\u{1B}]11;?\u{07}"),
        ])
    }

    // MARK: Sequences that arrive in parts

    @Test func sequenceThatIsStillArrivingIsKeptBack() {
        var splitter = RelaySplitter()

        #expect(splitter.split(Array("text\u{1B}[".utf8)[...]) == [output("text")])
        #expect(splitter.split(Array("6".utf8)[...]).isEmpty)
        #expect(splitter.split(Array("nmore".utf8)[...]) == [question("\u{1B}[6n"), output("more")])
    }

    @Test func loneEscapeIsKeptBackUntilWhatFollowsShowsWhatItStarts() {
        var splitter = RelaySplitter()

        #expect(splitter.split([0x1B][...]).isEmpty)
        #expect(splitter.split(Array("7x".utf8)[...]) == [output("\u{1B}7x")])
    }

    @Test(arguments: [
        "hi \u{1B}[31mred\u{1B}[0m \u{1B}[c\u{1B}]11;?\u{07}\u{1B}[6n\u{1B}P+q544e\u{1B}\\\u{1B}]2;title\u{07} end",
        "\u{1B}]11;?\u{1B}\\\u{1B}[?2026$p\u{1B}[?u\u{1B}[>q",
        "a\u{1B}_Gi=31,a=q;AAAA\u{1B}\\b\u{1B}[c",
        "\u{1B}]11;?\u{1B}[c\u{1B}\u{1B}[6n\u{1B}[3\u{1B}[c",
    ])
    func byteByByteGivesTheSamePieces(text: String) {
        #expect(splitBytewise(text) == split(text))
    }

    // MARK: Sequences too long to be questions

    @Test func longControlSequenceIsHandedOnUnexamined() {
        let text = "\u{1B}[" + String(repeating: "1;", count: 40) + "c"

        #expect(splitBytewise(text) == [output(text)])
    }

    /// herdr-core's `long_strings_pass_through_untouched`: a clipboard write of 2000
    /// characters, which happens to end in a question mark.
    @Test func longStringIsHandedOnUntouched() {
        let text = "\u{1B}]52;c;" + String(repeating: "A", count: 2000) + "?\u{07}after"

        #expect(splitBytewise(text) == [output(text)])
    }

    @Test func questionRightAfterALongStringIsStillFound() {
        let long = "\u{1B}]52;c;" + String(repeating: "A", count: 2000) + "\u{1B}\\"

        #expect(splitBytewise(long + "\u{1B}[c") == [output(long), question("\u{1B}[c")])
    }

    // MARK: Sequences that are cut short

    /// The second sequence is what takes a terminal out of the first, so it goes on
    /// with it, to every terminal, also when it looks like a question.
    @Test(arguments: [
        "\u{1B}]11;?\u{1B}[c",
        "\u{1B}[3\u{1B}[c",
        "\u{1B}\u{1B}[c",
        "\u{1B}(\u{1B}[c",
    ])
    func sequenceThatCutsAnotherShortAsksNothing(text: String) {
        #expect(split(text) == [output(text)])
    }

    @Test func questionAfterTheSequenceThatCutAnotherShortIsFoundAgain() {
        let pieces = split("\u{1B}[3\u{1B}[c\u{1B}[c")

        #expect(pieces == [output("\u{1B}[3\u{1B}[c"), question("\u{1B}[c")])
    }

    /// `SUB` cancels any sequence, and `CAN` a command.
    @Test(arguments: ["\u{1B}[6\u{1A}n", "\u{1B}]11;?\u{18}\u{07}", "\u{1B}]11;?\u{1A}\u{07}", "\u{1B}P+q544e\u{1A}\u{1B}\\"])
    func cancelledSequenceAsksNothing(text: String) {
        #expect(split(text) == [output(text)])
    }

    @Test func questionAfterACancelledSequenceIsFound() {
        let pieces = split("\u{1B}[6\u{1A}\u{1B}[c")

        #expect(pieces == [output("\u{1B}[6\u{1A}"), question("\u{1B}[c")])
    }

    // MARK: Bytes that are no part of a sequence

    /// A terminal carries out a control character in a control sequence where it
    /// stands, and reads on: `CAN` does not cancel it. Kept from the window with the
    /// question, a line feed would be lost.
    @Test(arguments: ["\u{1B}[6\u{18}n", "\u{1B}[6\nn", "\u{1B}[6\u{7F}n", "\u{1B}(\rB"])
    func sequenceWithAControlCharacterInItAsksNothing(text: String) {
        #expect(split(text) == [output(text)])
    }

    @Test func sequenceAfterOneWithAControlCharacterInItAsksNothing() {
        let pieces = split("\u{1B}[6\u{18}n\u{1B}[c\u{1B}[c")

        #expect(pieces == [output("\u{1B}[6\u{18}n\u{1B}[c"), question("\u{1B}[c")])
    }

    /// In a device control string a control character is a byte like any other.
    @Test func controlCharacterInAControlStringIsPartOfIt() {
        let text = "\u{1B}P+q54\u{18}4e\u{1B}\\"

        #expect(split(text) == [question(text)])
    }

    /// 0x9C is `ST` as one byte, which ends a string. Nothing after it is kept back.
    @Test(arguments: [Array("\u{1B}]11;?".utf8), Array("\u{1B}P+q544e".utf8)])
    func stringThatAnEightBitTerminatorEndsIsHandedOnAtOnce(start: [UInt8]) {
        let bytes = start + [0x9C] + Array("after".utf8)

        #expect(split(bytes: bytes) == [.output(bytes)])
    }

    /// The middle byte of `✓` is 0x9C as well.
    @Test func titleWithACharacterThatHoldsTheTerminatorByteIsHandedOn() {
        let text = "\u{1B}]2;✓ done\u{07}"

        #expect(splitBytewise(text) == [output(text)])
    }

    @Test func textInACommandMayBeOfAnyLanguage() {
        let text = "\u{1B}]2;café\u{07}\u{1B}[c"

        #expect(splitBytewise(text) == [output("\u{1B}]2;café\u{07}"), question("\u{1B}[c")])
    }

    @Test(arguments: [[0x1B, 0x5B, 0x36, 0x9B, 0x63], [0x1B, 0x5B, 0xC3, 0xA9, 0x63], [0x1B, 0x90, 0x63]] as [[UInt8]])
    func sequenceWithAnEightBitByteInItAsksNothing(bytes: [UInt8]) {
        #expect(split(bytes: bytes) == [.output(bytes)])
    }

    // MARK: Sequences that are not followed to their end

    @Test func questionAfterACharacterSetIsFound() {
        let pieces = split("\u{1B}(B\u{1B}[c")

        #expect(pieces == [output("\u{1B}(B"), question("\u{1B}[c")])
    }

    @Test func questionAfterAnImageIsFound() {
        let image = "\u{1B}_Gi=31,a=q;AAAA\u{1B}\\"

        #expect(split(image + "\u{1B}[c") == [output(image), question("\u{1B}[c")])
    }

    /// Inside an image a terminal is in a string, which the question would end.
    @Test func questionInsideAnImageAsksNothing() {
        let text = "\u{1B}_Gi=31,a=q;AA\u{1B}[c"

        #expect(split(text) == [output(text)])
    }

    /// The long string was handed on before its end was seen, and is followed to it:
    /// `BEL`, `CAN` and `SUB` end a command, and the next question is found.
    @Test(arguments: ["\u{07}", "\u{18}", "\u{1A}"])
    func questionAfterALongCommandThatAControlEndsIsFound(end: String) {
        let long = "\u{1B}]52;c;" + String(repeating: "A", count: 2000) + end

        #expect(splitBytewise(long + "\u{1B}[c") == [output(long), question("\u{1B}[c")])
    }

    /// An image's string ends at `ESC`, with the `ST` that follows it.
    @Test func questionAfterALongImageIsFound() {
        let image = "\u{1B}_Gf=24;" + String(repeating: "A", count: 2000) + "\u{1B}\\"

        #expect(splitBytewise(image + "\u{1B}[c") == [output(image), question("\u{1B}[c")])
    }

    /// `ST` as one byte ends a device control string.
    @Test func longControlStringThatAnEightBitTerminatorEndsIsFollowedToItsEnd() {
        var splitter = RelaySplitter()

        _ = splitter.split(Array(("\u{1B}Pq" + String(repeating: "#", count: 600)).utf8)[...])
        _ = splitter.split([0x9C][...])

        #expect(splitter.isBetweenSequences)
    }

    /// 0x9C in a long command that no character waits for may end it or not: the
    /// splitter is sure of nothing until the next sequence.
    @Test func eightBitByteOutsideACharacterInALongCommandEndsNothingThatIsSure() {
        var splitter = RelaySplitter()

        _ = splitter.split(Array(("\u{1B}]2;" + String(repeating: "A", count: 600)).utf8)[...])
        _ = splitter.split([0x9C, 0x07][...])

        #expect(!splitter.isBetweenSequences)
    }

    // MARK: Characters in commands

    /// The middle byte of `Ü` is 0x9C, which a title of German or of Cyrillic holds.
    @Test(arguments: ["Übersicht", "Москва", "月本有", "✓ done"])
    func titleWithACharacterThatHoldsTheTerminatorByteEndsAtItsBell(title: String) {
        var splitter = RelaySplitter()
        let text = "\u{1B}]0;" + title + "\u{07}"

        for byte in text.utf8 {
            _ = splitter.split([byte][...])
        }

        #expect(splitter.isBetweenSequences)
        #expect(splitter.split(Array("\u{1B}[c".utf8)[...]) == [question("\u{1B}[c")])
    }

    @Test func longTitleWithSuchCharactersIsFollowedToItsBell() {
        var splitter = RelaySplitter()
        let text = "\u{1B}]2;" + String(repeating: "Ü", count: 400) + "\u{07}"

        for byte in text.utf8 {
            _ = splitter.split([byte][...])
        }

        #expect(splitter.isBetweenSequences)
    }

    // MARK: A string a paint cut short

    @Test func restOfACommandThatAPaintCutIsDropped() {
        var splitter = RelaySplitter()

        _ = splitter.split(Array(("\u{1B}]52;c;" + String(repeating: "A", count: 600)).utf8)[...])

        splitter.terminalWasBroughtOutOfItsSequence()

        #expect(splitter.split(Array("AAAA".utf8)[...]).isEmpty)
        #expect(splitter.split(Array("AA\u{07}after\u{1B}[c".utf8)[...]) == [output("after"), question("\u{1B}[c")])
    }

    @Test func restOfAnImageThatAPaintCutIsDroppedUpToItsEscape() {
        var splitter = RelaySplitter()

        _ = splitter.split(Array(("\u{1B}_Gf=24;" + String(repeating: "A", count: 600)).utf8)[...])

        splitter.terminalWasBroughtOutOfItsSequence()

        #expect(splitter.split(Array("AAAA\u{1B}\\after".utf8)[...]) == [output("\u{1B}\\after")])
    }

    /// A paint between sequences drops nothing.
    @Test func paintBetweenSequencesDropsNothing() {
        var splitter = RelaySplitter()

        _ = splitter.split(Array("\u{1B}]2;title\u{07}".utf8)[...])

        splitter.terminalWasBroughtOutOfItsSequence()

        #expect(splitter.split(Array("text".utf8)[...]) == [output("text")])
    }

    // MARK: Half a character

    @Test func halfACharacterAtTheEndIsKeptBackUntilItIsWhole() {
        var splitter = RelaySplitter()

        let first = splitter.split((Array("start\n".utf8) + [0xE6, 0x97])[...])
        let rest = splitter.split([0xA5][...])

        #expect(first == [output("start\n")])
        #expect(rest == [output("日")])
    }

    @Test(arguments: [[0xC3], [0xE6, 0x97], [0xF0, 0x9F, 0x98]] as [[UInt8]])
    func firstBytesOfACharacterAreKeptBack(half: [UInt8]) {
        var splitter = RelaySplitter()

        #expect(splitter.split((Array("a".utf8) + half)[...]) == [output("a")])
        #expect(splitter.heldCharacter == half)
    }

    /// Whole characters, and bytes that start no character, go on at once.
    @Test(arguments: [
        Array("日".utf8), Array("😀".utf8), [0xA5], [0xFF], [0xC0], [0xE0, 0x80], [0xED, 0xA0], [0xF4, 0x90],
    ] as [[UInt8]])
    func bytesThatAreNoHalfOfACharacterGoOn(bytes: [UInt8]) {
        #expect(split(bytes: bytes) == [.output(bytes)])
    }

    /// Text after half a character goes on with it, which SwiftTerm shows as U+FFFD and the
    /// text.
    @Test func halfACharacterThatTextCutsShortGoesOnWithIt() {
        var splitter = RelaySplitter()

        _ = splitter.split((Array("last".utf8) + [0xC3])[...])

        #expect(splitter.split(Array("next-ok".utf8)[...]) == [.output([0xC3] + Array("next-ok".utf8))])
    }

    /// A sequence cuts the character short: what came of it goes on before the sequence.
    @Test func halfACharacterThatASequenceCutsShortGoesOnBeforeIt() {
        var splitter = RelaySplitter()

        _ = splitter.split([0xE6][...])

        #expect(splitter.split(Array("\u{1B}[c".utf8)[...]) == [.output([0xE6]), question("\u{1B}[c")])
    }

    /// Inside a string the bytes are no text of the terminal's.
    @Test func halfACharacterInsideAStringGoesOn() {
        var splitter = RelaySplitter()
        let start = Array(("\u{1B}]52;c;" + String(repeating: "A", count: 600)).utf8) + [0xE6]

        #expect(splitter.split(start[...]) == [.output(start)])
    }

    // MARK: Where a sequence ends

    @Test func terminalIsInsideAStringThatWasHandedOnBeforeItsEnd() {
        var splitter = RelaySplitter()

        _ = splitter.split(Array(("\u{1B}]52;c;" + String(repeating: "A", count: 600)).utf8)[...])

        #expect(!splitter.isBetweenSequences)

        _ = splitter.split(Array("\u{1B}\\".utf8)[...])

        #expect(splitter.isBetweenSequences)
    }

    @Test func endOfASequenceIsMarkedOnceWhenAskedFor() {
        var splitter = RelaySplitter()

        _ = splitter.split(Array(("\u{1B}_Gf=24;" + String(repeating: "A", count: 600)).utf8)[...])

        splitter.marksTheEndOfASequence = true

        let pieces = splitter.split(Array("AAAA\u{1B}\\after\u{1B}[3\u{1B}[m".utf8)[...])

        #expect(pieces == [output("AAAA\u{1B}\\"), .betweenSequences, output("after\u{1B}[3\u{1B}[m")])
        #expect(!splitter.marksTheEndOfASequence)
    }

    @Test func nothingIsMarkedBetweenSequences() {
        var splitter = RelaySplitter()

        splitter.marksTheEndOfASequence = true

        #expect(splitter.split(Array("text\u{1B}[31m".utf8)[...]) == [output("text\u{1B}[31m")])
        #expect(splitter.marksTheEndOfASequence)
    }

    // MARK: Erasing the screen

    /// Read whole and byte by byte.
    @Test(arguments: [
        ("\u{1B}[2J", true),
        ("text\u{1B}[H\u{1B}[2J\u{1B}[3Jmore", true),
        ("\u{1B}[02J", true),
        ("\u{1B}[2;1J", true),
        ("\u{1B}]2;title\u{1B}[2J", true),
        ("\u{1B}[J", false),
        ("\u{1B}[1J", false),
        ("\u{1B}[3J", false),
        ("\u{1B}[22J", false),
        ("\u{1B}[1;2J", false),
        ("\u{1B}[?2J", false),
        ("\u{1B}[2K", false),
        ("[2J", false),
        ("\u{1B}]2;[2J\u{07}", false),
    ])
    func eraseOfTheScreenIsNoted(text: String, expected: Bool) {
        var whole = RelaySplitter()
        var cut = RelaySplitter()

        _ = whole.split(Array(text.utf8)[...])

        for byte in text.utf8 {
            _ = cut.split([byte])
        }

        #expect(whole.erasedTheScreen == expected)
        #expect(cut.erasedTheScreen == expected)
    }

    // MARK: Nothing is lost

    @Test func piecesTogetherAreTheOutput() {
        let text = "hi \u{1B}[31mred\u{1B}[0m \u{1B}[c\u{1B}]11;?\u{07}\u{1B}[6n\u{1B}P+q544e\u{1B}\\\u{1B}]2;title\u{07} end"
        var joined: [UInt8] = []

        for piece in splitBytewise(text) {
            switch piece {
            case .output(let bytes), .question(let bytes):
                joined += bytes

            case .betweenSequences, .applicationCommand:
                Issue.record("Nobody asked for a place to be marked")
            }
        }

        #expect(joined == Array(text.utf8))
    }
}
