//
//  RelaySplitter+Characters.swift
//  Zutto
//

// Finding half a character at the end of the output, which the splitter keeps back.

nonisolated extension RelaySplitter {
    /// How many bytes at the end of the text start a character in UTF-8 and are fewer
    /// than it takes: a byte that starts one, and the bytes that go on from it.
    static func halfACharacter(endingWith text: [UInt8]) -> Int {
        guard !text.isEmpty else {
            return 0
        }

        for count in 1...min(3, text.count) {
            let byte = text[text.count - count]

            if Self.continuations.contains(byte) {
                continue
            }

            let length: Int

            switch byte {
            case 0xC2...0xDF:
                length = 2

            case 0xE0...0xEF:
                length = 3

            case 0xF0...0xF4:
                length = 4

            default:
                return 0
            }

            return count < length ? count : 0
        }

        return 0
    }

    /// The bytes that go on from the first byte of a character in UTF-8.
    static let continuations: ClosedRange<UInt8> = 0x80...0xBF
}
