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
///
/// Half a character at the end of the output, the first bytes of a character such as
/// `日` whose last bytes have yet to come, is kept back as well, while a terminal is
/// between sequences: a terminal that is painted meanwhile (`RelayScreen.paint()`)
/// would lose the half it held, and read the rest alone. Half a character left when the
/// shell ends is never handed on: neither terminal read it, so both stay the same, and
/// it would show as nothing whole.
///
/// A string handed on before its end was in sight is followed to its end where that can
/// be told (`RelaySplitter+Strings.swift`).
nonisolated struct RelaySplitter {
    /// A control sequence longer than this is not a question.
    static let longestControlSequence = 64

    /// An `OSC` or a `DCS` longer than this is not a question.
    static let longestString = 512

    static let escape: UInt8 = 0x1B

    /// An escape sequence that is still arriving. It starts with `ESC`.
    private(set) var held: [UInt8] = []

    /// The first bytes of a character that is still arriving, at the end of the output.
    /// Set by this type's own files alone, as the rest of what follows.
    var heldCharacter: [UInt8] = []

    /// Whether a terminal that read everything handed on so far is sure to be between
    /// sequences. Half a character is never handed on, so such a terminal holds none.
    var isBetweenSequences = true

    /// The string such a terminal is inside, when one was handed on before its end and
    /// it is known where that is (`RelaySplitter+Strings.swift`).
    var openString: OpenString?

    /// How many more bytes the character that is arriving in that string takes.
    var characterBytesToCome = 0

    /// Whether the rest of that string is dropped: a paint cut it short in both
    /// terminals, which are between sequences since.
    var dropsTheOpenString = false

    /// Whether the place where a terminal is sure to be between sequences again is
    /// marked among the pieces (`RelayPiece.betweenSequences`), once, the next time it
    /// is: a window's terminal waits there for its paint.
    var marksTheEndOfASequence = false

    /// Whether the places where an application command starts are marked among the
    /// pieces (`RelayPiece.applicationCommand`): while the window's terminal has a
    /// picture that is unfinished.
    var marksApplicationCommands = false

    /// What the output says of the pictures programs send.
    var graphics = GraphicsWatch()

    /// Whether the output erased the screen, `CSI 2 J`, since whoever asks took this back.
    /// A terminal then drops a picture that is unfinished, and those that are not placed.
    var erasedTheScreen = false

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
        var run = heldCharacter
        var rest = input

        heldCharacter.removeAll()

        while let byte = rest.first {
            guard held.isEmpty else {
                held.append(byte)
                rest = rest.dropFirst()
                settle(&pieces, &run)

                continue
            }

            let text = rest.prefix { $0 != Self.escape }

            takeText(text, &pieces, &run)
            rest = rest[text.endIndex...]

            if !rest.isEmpty {
                startASequence()
                held.append(Self.escape)
                rest = rest.dropFirst()
            }
        }

        holdHalfACharacter(&run)

        if !run.isEmpty {
            pieces.append(.output(run))
        }

        return pieces
    }

    /// A paint brought a terminal that read everything handed on so far out of whatever
    /// sequence it was in, as `SUB` does. The next sequence can be a question again. The
    /// rest of a string it was inside is dropped, for every terminal, so that it does
    /// not show as text.
    ///
    /// A sequence that is kept back here is not touched: no terminal has read any of
    /// it yet, and it goes on whole when the rest of it arrives.
    mutating func terminalWasBroughtOutOfItsSequence() {
        isBetweenSequences = true
        dropsTheOpenString = openString != nil
    }

    /// Hands on the sequence that is kept back, once it is whole.
    private mutating func settle(_ pieces: inout [RelayPiece], _ run: inout [UInt8]) {
        switch verdict {
        case .pending:
            return

        case .passes:
            if Self.erasesTheScreen(held) {
                erasedTheScreen = true
                graphics.screenWasErased()
            }

            run.append(contentsOf: held)
            comeBetweenSequences(&pieces, &run)

        case .asks:
            if isBetweenSequences {
                ask(&pieces, &run)
            } else {
                run.append(contentsOf: held)
                comeBetweenSequences(&pieces, &run)
            }

        case .abandoned:
            if held[1] == UInt8(ascii: "_") {
                graphics.commandStarted()
                markTheApplicationCommand(&pieces, &run)
            }

            run.append(contentsOf: held)
            isBetweenSequences = false
            follow(abandoned: held)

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

    /// Whether a whole sequence is `CSI 2 J`. The one with a `?`, which spares protected
    /// text, leaves a terminal's pictures alone.
    private static func erasesTheScreen(_ sequence: [UInt8]) -> Bool {
        guard sequence.starts(with: [escape, UInt8(ascii: "[")]), sequence.last == UInt8(ascii: "J") else {
            return false
        }

        let first = sequence.dropFirst(2).dropLast().prefix { $0 != UInt8(ascii: ";") }

        return Int(String(decoding: first, as: UTF8.self)) == 2
    }

    private mutating func markTheApplicationCommand(_ pieces: inout [RelayPiece], _ run: inout [UInt8]) {
        guard marksApplicationCommands else {
            return
        }

        if !run.isEmpty {
            pieces.append(.output(run))
            run.removeAll(keepingCapacity: true)
        }

        pieces.append(.applicationCommand)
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
