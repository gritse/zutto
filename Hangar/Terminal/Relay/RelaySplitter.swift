//
//  RelaySplitter.swift
//  Hangar
//

/// Splits what a shell prints into the escape sequences that may be questions to the
/// terminal, each on its own, and everything else.
///
/// The output arrives in pieces that end anywhere. An escape sequence that is still
/// arriving is kept back until it is whole, so no piece ever ends inside one. A sequence
/// that grows longer than any question is handed on as it is, unexamined.
///
/// Which sequences may be questions is what herdr-core's `judge()` looks for (`relay.rs`
/// at `d214843`):
///
/// - a control sequence, `CSI`, that ends in `c`, `n`, `p`, `q`, `t` or `u`
/// - an operating system command, `OSC`, with a `?` in it
/// - a device control string, `DCS`, that starts with `$q` or `+q`
///
/// Where a sequence ends follows SwiftTerm's parser (`EscapeSequenceParser.swift`
/// 1646–1672 at `6d86d9f`): `BEL` and `ST` end a string, `ESC` cuts any sequence short
/// and starts the next, and `CAN` and `SUB` cancel one.
///
/// A question is given to a terminal alone, and is kept from the window when it was
/// answered. That is only right where the terminal is between sequences. After a
/// sequence that was cut short, the next one is what takes a terminal out of the first,
/// and a window that did not get it would stay inside. So a sequence is a question only
/// when the one before it ended as it should. After one that was cut short, or handed
/// on unexamined, the next goes on with the rest, whatever it is.
nonisolated struct RelaySplitter {
    /// A control sequence longer than this is not a question.
    static let longestControlSequence = 64

    /// An `OSC` or a `DCS` longer than this is not a question.
    static let longestString = 512

    /// An escape sequence that is still arriving. It starts with `ESC`.
    private var held: [UInt8] = []

    /// Whether a terminal that read everything handed on so far is sure to be between
    /// sequences.
    private var isBetweenSequences = true

    /// What became of the sequence that is kept back, after one more byte.
    private enum Verdict {
        /// It is still arriving.
        case pending

        /// It is whole and asks nothing.
        case passes

        /// It is whole and may be a question.
        case asks

        /// It is handed on without its end in sight: it is too long to be a question,
        /// or a kind of string that is not followed. A terminal may be anywhere in it.
        case abandoned

        /// An `ESC` cut it short. Its last bytes, this many, start the next sequence.
        case cutShort(next: Int)
    }

    /// Splits the next bytes of the output.
    ///
    /// - Returns: The pieces that are whole by now, in order. Bytes that ask nothing
    ///   come as one piece for as long as no question interrupts them.
    mutating func split(_ input: ArraySlice<UInt8>) -> [RelayPiece] {
        var pieces: [RelayPiece] = []
        var run: [UInt8] = []
        var rest = input

        while let byte = rest.first {
            guard held.isEmpty else {
                held.append(byte)
                rest = rest.dropFirst()
                settle(&pieces, &run)

                continue
            }

            let text = rest.prefix { $0 != Self.escape }

            run.append(contentsOf: text)
            rest = rest[text.endIndex...]

            if !rest.isEmpty {
                held.append(Self.escape)
                rest = rest.dropFirst()
            }
        }

        if !run.isEmpty {
            pieces.append(.output(run))
        }

        return pieces
    }

    /// Hands on the sequence that is kept back, once it is whole.
    private mutating func settle(_ pieces: inout [RelayPiece], _ run: inout [UInt8]) {
        switch verdict {
        case .pending:
            return

        case .passes:
            run.append(contentsOf: held)
            isBetweenSequences = true

        case .asks:
            if isBetweenSequences {
                ask(&pieces, &run)
            } else {
                run.append(contentsOf: held)
            }

            isBetweenSequences = true

        case .abandoned:
            run.append(contentsOf: held)
            isBetweenSequences = false

        case .cutShort(let next):
            run.append(contentsOf: held.dropLast(next))
            held.removeFirst(held.count - next)
            isBetweenSequences = false

            // What started may be whole already, as `ESC c` is.
            settle(&pieces, &run)

            return
        }

        held.removeAll(keepingCapacity: true)
    }

    /// Hands on the sequence that is kept back as a question, after the bytes before it.
    private func ask(_ pieces: inout [RelayPiece], _ run: inout [UInt8]) {
        if !run.isEmpty {
            pieces.append(.output(run))
            run.removeAll(keepingCapacity: true)
        }

        pieces.append(.question(held))
    }

    // MARK: Judging the sequence that is kept back

    private var verdict: Verdict {
        guard held.count > 1, let last = held.last else {
            return .pending
        }

        switch held[1] {
        case UInt8(ascii: "["):
            return controlSequenceVerdict(last: last)

        case UInt8(ascii: "]"), UInt8(ascii: "P"):
            return stringVerdict(last: last)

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

        if Self.cancels.contains(last) {
            return .passes
        }

        return held.count > Self.longestControlSequence ? .abandoned : .pending
    }

    /// `OSC` and `DCS`: a body, then `ST`, or `BEL` for an `OSC`.
    private func stringVerdict(last: UInt8) -> Verdict {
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

        if Self.cancels.contains(last) {
            return .passes
        }

        // `BEL` ends a command, and is a byte like any other in a device control string.
        if last == Self.bell, held[1] == UInt8(ascii: "]") {
            return isRequest ? .asks : .passes
        }

        return held.count > Self.longestString ? .abandoned : .pending
    }

    /// Any other sequence: intermediate bytes, if any, then a final byte.
    private func escapeVerdict(last: UInt8) -> Verdict {
        if last == Self.escape {
            return .cutShort(next: 1)
        }

        // `ESC _`, `ESC ^` and `ESC X` open strings that no question comes in, such as
        // an image. They are not followed to their end.
        if held.count == 2, Self.unfollowedStrings.contains(last) {
            return .abandoned
        }

        if Self.escapeFinals.contains(last) || Self.cancels.contains(last) {
            return .passes
        }

        guard Self.intermediates.contains(last) else {
            return .abandoned
        }

        return held.count > Self.longestControlSequence ? .abandoned : .pending
    }

    /// Whether the string that is kept back, which is whole, may be a question.
    private var isRequest: Bool {
        let body = held[2...]

        guard held[1] == UInt8(ascii: "]") else {
            return body.starts(with: Self.settingRequest) || body.starts(with: Self.capabilityRequest)
        }

        return body.contains(UInt8(ascii: "?"))
    }

    // MARK: Bytes

    private static let escape: UInt8 = 0x1B
    private static let bell: UInt8 = 0x07

    /// `CAN` and `SUB`, which cancel any sequence where they stand.
    private static let cancels: Set<UInt8> = [0x18, 0x1A]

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
