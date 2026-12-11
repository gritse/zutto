//
//  RelaySplitter+Verdict.swift
//  Zutto
//

// Judging the sequence that is kept back: whether it is whole, and whether it may be a
// question.
//
// Where a sequence ends follows SwiftTerm's parser, so that the splitter and a terminal
// agree on what one sequence is (`EscapeSequenceParser.swift` 340–470 and 1646–1672 at
// `6d86d9f`; `SwiftTermParserTests` asks a terminal the same):
//
// - `ESC` cuts any sequence short and starts the next. A command, `OSC`, that it cuts
//   short is still read.
// - `SUB` cancels any sequence.
// - `CAN` cancels a command, and nothing else. In a control sequence it is a control
//   character like the others: a terminal carries it out where it stands, and the
//   sequence goes on. Kept from the window with a question that was answered, a line
//   feed in it would be lost, so a control sequence with a control character in it is
//   handed on as it is, and the window answers.
// - A byte from 0x80 on takes a terminal somewhere else, or nowhere, depending on where
//   it stands: 0x9C ends a string, unless it is the middle of a character in a command.
//   A sequence with such a byte in it is handed on as it is. A command may hold any
//   other of them, as text.

nonisolated extension RelaySplitter {
    var verdict: Verdict {
        guard held.count > 1, let last = held.last else {
            return .pending
        }

        switch held[1] {
        case UInt8(ascii: "["):
            return controlSequenceVerdict(last: last)

        case UInt8(ascii: "]"):
            return commandVerdict(last: last)

        case UInt8(ascii: "P"):
            return controlStringVerdict(last: last)

        default:
            return escapeVerdict(last: last)
        }
    }

    /// `CSI`: parameters, then a final byte.
    private func controlSequenceVerdict(last: UInt8) -> Verdict {
        guard held.count > 2 else {
            return .pending
        }

        if Self.controlSequenceFinals.contains(last) {
            return Self.askingFinals.contains(last) ? .asks : .passes
        }

        if last == Self.escape {
            return .cutShort(next: 1)
        }

        if last == Self.substitute {
            return .passes
        }

        guard Self.controlSequenceBody.contains(last) else {
            return .abandoned
        }

        return held.count > Self.longestControlSequence ? .abandoned : .pending
    }

    /// `OSC`: a body, then `BEL` or `ST`.
    private func commandVerdict(last: UInt8) -> Verdict {
        if let verdict = stringEnd(last: last) {
            return verdict
        }

        if last == Self.bell {
            return isRequest ? .asks : .passes
        }

        if last == Self.cancel {
            return .passes
        }

        // The end of the string, or the middle of a character such as `✓`.
        if last == Self.stringTerminator {
            return .abandoned
        }

        return held.count > Self.longestString ? .abandoned : .pending
    }

    /// `DCS`: a body, then `ST`.
    private func controlStringVerdict(last: UInt8) -> Verdict {
        if let verdict = stringEnd(last: last) {
            return verdict
        }

        if Self.eightBitControls.contains(last) {
            return .abandoned
        }

        return held.count > Self.longestString ? .abandoned : .pending
    }

    /// Any other sequence: intermediate bytes, if any, then a final byte.
    private func escapeVerdict(last: UInt8) -> Verdict {
        // `ESC _`, `ESC ^` and `ESC X` open strings that no question comes in, such as
        // an image. They are not followed to their end.
        if held.count == 2, Self.unfollowedStrings.contains(last) {
            return .abandoned
        }

        if Self.escapeFinals.contains(last) || last == Self.substitute {
            return .passes
        }

        if last == Self.escape {
            return .cutShort(next: 1)
        }

        guard Self.intermediates.contains(last) else {
            return .abandoned
        }

        return held.count > Self.longestControlSequence ? .abandoned : .pending
    }

    /// Whether a string ended with its last byte, in a way a command and a device
    /// control string share, or `nil` when it did not.
    private func stringEnd(last: UInt8) -> Verdict? {
        // An `ESC` in a string is the first byte of `ST` when `\` follows. With anything
        // else it cut the string short.
        if held.count > 3, held[held.count - 2] == Self.escape {
            guard last == UInt8(ascii: "\\") else {
                return .cutShort(next: 2)
            }

            return isRequest ? .asks : .passes
        }

        if last == Self.escape {
            return .pending
        }

        return last == Self.substitute ? .passes : nil
    }

    /// Whether the string that is kept back, which is whole, may be a question: for a
    /// command, `?` is one of its parameters, and not in one, as in a link's query.
    ///
    /// A command that asks for one color and sets another, as `OSC 10 ; ? ; #0000ff`
    /// does, is no question: kept from the window, the window would never get the
    /// setting. It goes on with the rest, and the window answers it. The headless
    /// terminal takes the setting, and what it answers is dropped, as for any output
    /// (`RelayScreen`), which also makes the window owe that answer.
    private var isRequest: Bool {
        let body = held[2...]

        guard held[1] == UInt8(ascii: "]") else {
            return body.starts(with: Self.settingRequest) || body.starts(with: Self.capabilityRequest)
        }

        let parameters = Array(body.dropLast(held.last == Self.bell ? 1 : 2).split(separator: UInt8(ascii: ";")))

        guard parameters.contains(where: Self.isQuestionMark) else {
            return false
        }

        return !Self.setsAColor(parameters)
    }

    private static func isQuestionMark(_ parameter: ArraySlice<UInt8>) -> Bool {
        parameter.elementsEqual([UInt8(ascii: "?")])
    }

    /// Whether a color command sets a color besides asking for one: `OSC 4`, whose
    /// parameters are pairs of a color's number and its value, or one of `OSC 10` to
    /// `OSC 19`, whose parameters are the values of the colors from its own on. A value
    /// that is not `?` sets that color.
    private static func setsAColor(_ parameters: [ArraySlice<UInt8>]) -> Bool {
        guard let first = parameters.first, let command = Int(String(decoding: first, as: UTF8.self)) else {
            return false
        }

        let values: [ArraySlice<UInt8>]

        switch command {
        case 4:
            values = stride(from: 2, to: parameters.count, by: 2).map { parameters[$0] }

        case 10...19:
            values = Array(parameters.dropFirst())

        default:
            return false
        }

        return values.contains { !isQuestionMark($0) }
    }

    // MARK: Bytes

    private static let bell: UInt8 = 0x07
    private static let cancel: UInt8 = 0x18
    private static let substitute: UInt8 = 0x1A

    /// `ST` as one byte.
    private static let stringTerminator: UInt8 = 0x9C

    /// The controls that are one byte from 0x80 on, `ST` among them.
    private static let eightBitControls: ClosedRange<UInt8> = 0x80...0x9F

    /// The parameter and intermediate bytes of a control sequence.
    private static let controlSequenceBody: ClosedRange<UInt8> = 0x20...0x3F

    /// The bytes a control sequence ends in.
    private static let controlSequenceFinals: ClosedRange<UInt8> = 0x40...0x7E

    /// The final bytes of the control sequences that may be questions.
    private static let askingFinals = Set("cnpqtu".utf8)

    /// The bytes that may stand between `ESC` and the final byte of a sequence that is
    /// neither a control sequence nor a string, as `(` does in `ESC ( B`.
    private static let intermediates: ClosedRange<UInt8> = 0x20...0x2F

    /// The bytes such a sequence ends in.
    private static let escapeFinals: ClosedRange<UInt8> = 0x30...0x7E

    /// What follows `ESC` to open a string that is not followed: `APC`, `PM` and `SOS`.
    private static let unfollowedStrings = Set("_^X".utf8)

    /// How a `DCS` that asks for a setting starts: DECRQSS.
    private static let settingRequest = Array("$q".utf8)

    /// How a `DCS` that asks for a terminfo capability starts: XTGETTCAP.
    private static let capabilityRequest = Array("+q".utf8)
}
