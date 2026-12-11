//
//  RelaySplitter+Characters.swift
//  Zutto
//

// Characters in UTF-8 whose bytes are still arriving: half a character at the end of
// the output, which the splitter keeps back, and one in the middle of a string, whose
// bytes from 0x80 on are no controls.

nonisolated extension RelaySplitter {
    /// Keeps back the first bytes of a character at the end of the run whose other bytes
    /// are still to come, where a terminal would read them as text.
    mutating func holdHalfACharacter(_ run: inout [UInt8]) {
        guard held.isEmpty, isBetweenSequences, openString == nil else {
            return
        }

        var half = Self.halfACharacter(endingWith: run[...])

        // SwiftTerm shows a first byte that its second cannot follow as U+FFFD at once
        // (an overlong form, a surrogate, a value above U+10FFFF): that is no half.
        if half > 1, !Self.canFollow(run[run.count - half + 1], run[run.count - half]) {
            half = 0
        }

        heldCharacter = Array(run.suffix(half))
        run.removeLast(half)
    }

    /// How many bytes at the end of the text start a character in UTF-8 and are fewer
    /// than it takes: a byte that starts one, and the bytes that go on from it.
    static func halfACharacter(endingWith text: ArraySlice<UInt8>) -> Int {
        guard !text.isEmpty else {
            return 0
        }

        for count in 1...min(3, text.count) {
            let byte = text[text.endIndex - count]

            if Self.continuations.contains(byte) {
                continue
            }

            return count < characterLength(startingWith: byte) ? count : 0
        }

        return 0
    }

    /// How many more bytes the character at the end of the text takes, as SwiftTerm
    /// counts in a string (`EscapeSequenceParser.stringExpectsUTF8Continuation`).
    static func bytesToCome(after text: ArraySlice<UInt8>) -> Int {
        let half = halfACharacter(endingWith: text)

        guard half > 0 else {
            return 0
        }

        return characterLength(startingWith: text[text.endIndex - half]) - half
    }

    /// How many bytes a character in UTF-8 takes that starts with this one: 1 for any
    /// byte that starts none.
    static func characterLength(startingWith byte: UInt8) -> Int {
        switch byte {
        case 0xC2...0xDF:
            2

        case 0xE0...0xEF:
            3

        case 0xF0...0xF4:
            4

        default:
            1
        }
    }

    /// Whether a byte can be the second of a character in UTF-8 that starts with `first`,
    /// as Unicode's table 3-7 has it, and SwiftTerm reads it.
    static func canFollow(_ second: UInt8, _ first: UInt8) -> Bool {
        switch first {
        case 0xE0:
            (0xA0...0xBF).contains(second)

        case 0xED:
            (0x80...0x9F).contains(second)

        case 0xF0:
            (0x90...0xBF).contains(second)

        case 0xF4:
            (0x80...0x8F).contains(second)

        default:
            continuations.contains(second)
        }
    }

    /// The bytes that go on from the first byte of a character in UTF-8.
    static let continuations: ClosedRange<UInt8> = 0x80...0xBF
}
