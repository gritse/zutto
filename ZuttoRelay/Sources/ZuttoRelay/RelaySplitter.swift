//
//  RelaySplitter.swift
//  Zutto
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
/// - an operating system command, `OSC`, with `?` as one of its parameters, unless it
///   sets a color besides, which the window is to get
/// - a device control string, `DCS`, that starts with `$q` or `+q`
///
/// Where a sequence ends follows SwiftTerm's parser, which `RelaySplitter+Verdict.swift`
/// spells out.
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

    static let escape: UInt8 = 0x1B

    /// An escape sequence that is still arriving. It starts with `ESC`.
    private(set) var held: [UInt8] = []

    /// Whether a terminal that read everything handed on so far is sure to be between
    /// sequences.
    private var isBetweenSequences = true

    /// What became of the sequence that is kept back, after one more byte.
    enum Verdict {
        /// It is still arriving.
        case pending

        /// It is whole and asks nothing. A terminal is between sequences after it.
        case passes

        /// It is whole and may be a question.
        case asks

        /// It is handed on without its end in sight: it is too long to be a question,
        /// it is a kind of string that is not followed, or a byte in it may have taken
        /// a terminal anywhere.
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

    /// A terminal that read everything handed on so far was brought out of whatever
    /// sequence it was in, as `SUB` does. The next sequence can be a question again.
    ///
    /// A sequence that is kept back here is not touched: no terminal has read any of
    /// it yet, and it goes on whole when the rest of it arrives.
    mutating func terminalIsBetweenSequences() {
        isBetweenSequences = true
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
}
