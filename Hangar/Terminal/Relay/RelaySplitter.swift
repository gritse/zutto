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
/// Where a sequence ends follows SwiftTerm's parser, so that the splitter and the
/// terminal agree on what one sequence is: `ESC`, `CAN` and `SUB` end a string as well
/// as `BEL` and `ST`, and they cut a control sequence short.
nonisolated struct RelaySplitter {
    /// A control sequence longer than this is not a question.
    static let longestControlSequence = 64

    /// An `OSC` or a `DCS` longer than this is not a question.
    static let longestString = 512

    /// An escape sequence that is still arriving. It starts with `ESC`.
    private var held: [UInt8] = []

    /// What became of the sequence that is kept back, after one more byte.
    private enum Verdict {
        /// It is still arriving.
        case pending

        /// It is whole, or too long to be a question, and asks nothing.
        case passes

        /// It is whole and may be a question.
        case asks

        /// It ended before its last bytes, which start the next sequence.
        case endedBefore(last: Int, asks: Bool)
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
            held.removeAll(keepingCapacity: true)

        case .asks:
            ask(held[...], &pieces, &run)
            held.removeAll(keepingCapacity: true)

        case .endedBefore(let last, let asks):
            let ended = held.dropLast(last)
            let next = Array(held.suffix(last))

            if asks {
                ask(ended, &pieces, &run)
            } else {
                run.append(contentsOf: ended)
            }

            held = next

            // What started may be whole already, as `ESC c` is.
            settle(&pieces, &run)
        }
    }

    private func ask(_ sequence: ArraySlice<UInt8>, _ pieces: inout [RelayPiece], _ run: inout [UInt8]) {
        if !run.isEmpty {
            pieces.append(.output(run))
            run.removeAll(keepingCapacity: true)
        }

        pieces.append(.question(Array(sequence)))
    }

    // MARK: Judging the sequence that is kept back

    private var verdict: Verdict {
        guard held.count > 1, let last = held.last else {
            return .pending
        }

        switch held[1] {
        case Self.escape:
            return .endedBefore(last: 1, asks: false)

        case UInt8(ascii: "["):
            return controlSequenceVerdict(last: last)

        case UInt8(ascii: "]"), UInt8(ascii: "P"):
            return stringVerdict(last: last)

        default:
            // A two-byte sequence, such as `ESC 7`, or the start of a string that no
            // question comes in: `ESC _`, which opens an image.
            return .passes
        }
    }

    private func controlSequenceVerdict(last: UInt8) -> Verdict {
        guard held.count > 2 else {
            return .pending
        }

        if Self.finalBytes.contains(last) {
            return Self.askingFinalBytes.contains(last) ? .asks : .passes
        }

        if last == Self.escape {
            return .endedBefore(last: 1, asks: false)
        }

        if Self.cancels.contains(last) {
            return .passes
        }

        return held.count > Self.longestControlSequence ? .passes : .pending
    }

    private func stringVerdict(last: UInt8) -> Verdict {
        let body = held[2...]

        // `ESC` ends a string. With `\` it is the string's terminator, `ST`. With
        // anything else it starts the next sequence.
        if held.count > 3, held[held.count - 2] == Self.escape {
            guard last == UInt8(ascii: "\\") else {
                return .endedBefore(last: 2, asks: asks(body.dropLast(2)))
            }

            return asks(body) ? .asks : .passes
        }

        if last == Self.escape {
            return .pending
        }

        let isCommand = held[1] == UInt8(ascii: "]")

        if Self.cancels.contains(last) || (isCommand && last == Self.bell) {
            return asks(body) ? .asks : .passes
        }

        return held.count > Self.longestString ? .passes : .pending
    }

    /// Whether a string that is whole may be a question: its body, after `ESC ]` or
    /// `ESC P`.
    private func asks(_ body: ArraySlice<UInt8>) -> Bool {
        guard held[1] == UInt8(ascii: "]") else {
            return body.starts(with: Self.settingRequest) || body.starts(with: Self.capabilityRequest)
        }

        return body.contains(UInt8(ascii: "?"))
    }

    // MARK: Bytes

    private static let escape: UInt8 = 0x1B
    private static let bell: UInt8 = 0x07

    /// `CAN` and `SUB`, which end any sequence where they stand.
    private static let cancels: Set<UInt8> = [0x18, 0x1A]

    /// The bytes a control sequence ends in.
    private static let finalBytes: ClosedRange<UInt8> = 0x40...0x7E

    /// The final bytes of the control sequences that may be questions.
    private static let askingFinalBytes = Set("cnpqtu".utf8)

    /// How a `DCS` that asks for a setting starts: DECRQSS.
    private static let settingRequest = Array("$q".utf8)

    /// How a `DCS` that asks for a terminfo capability starts: XTGETTCAP.
    private static let capabilityRequest = Array("+q".utf8)
}
