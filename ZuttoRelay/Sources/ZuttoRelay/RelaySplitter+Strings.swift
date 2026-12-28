//
//  RelaySplitter+Strings.swift
//  Zutto
//

// Strings handed on before their end was in sight, followed to their end through the
// text that comes after them, as SwiftTerm's parser reads them (`EscapeSequenceParser`
// 340–470 at the fork's `1.99.6-hangar` tag):
//
// - A command, `OSC`, and an application command, `APC` (a kitty image), end at `BEL`,
//   `CAN` or `SUB`. A byte from 0x80 to 0x9F is part of a character while one is
//   arriving, as `Ü` is `C3 9C`; anywhere else it may take a terminal anywhere.
// - A device control string, `DCS` (a sixel image), and `SOS` and `PM`, end at `SUB`
//   or at `ST` as one byte. Any other byte from 0x80 on may take a terminal anywhere.
// - `ESC` takes a terminal out of any string: the splitter's sequences follow from it.
//
// Where a byte may take a terminal anywhere, the splitter stops following the string,
// and is sure of nothing until the next sequence is whole, as before.

nonisolated extension RelaySplitter {
    /// What kind of string a terminal is inside, by what ends it.
    enum OpenString: Equatable {
        /// `OSC` and `APC`.
        case command

        /// `DCS`, `SOS` and `PM`.
        case controlString
    }

    /// Follows the string that was handed on before its end, when its end can be told.
    mutating func follow(abandoned sequence: [UInt8]) {
        openString = Self.openString(abandoning: sequence)
        characterBytesToCome = openString == .command ? Self.bytesToCome(after: sequence[...]) : 0
    }

    /// An `ESC` starts a sequence, which takes a terminal out of a string it was in.
    /// The rest of a string that was dropped ends with it.
    mutating func startASequence() {
        graphics.commandEnded()
        openString = nil
        characterBytesToCome = 0
        dropsTheOpenString = false
    }

    /// Hands on text, up to an `ESC`: inside a string that is followed, up to the place
    /// where it ends, which is marked when that was asked for, and then the rest.
    mutating func takeText(_ text: ArraySlice<UInt8>, _ pieces: inout [RelayPiece], _ run: inout [UInt8]) {
        guard let kind = openString else {
            run.append(contentsOf: text)

            return
        }

        guard let (end, ends) = self.end(of: kind, in: text) else {
            graphics.commandGoesOn(with: text)

            if !dropsTheOpenString {
                run.append(contentsOf: text)
            }

            return
        }

        let wasDropped = dropsTheOpenString

        // `CAN` and `SUB` have a terminal drop the command. At a byte from 0x80 on it is
        // taken for what it said so far: a terminal keeps such a byte as a part of it, but
        // where a read begins with one, and carries it out at its end, which is not
        // followed any more.
        if let last = text[..<end].last, last == Self.cancel || last == Self.substitute {
            graphics.commandDropped()
        } else {
            graphics.commandGoesOn(with: text[..<end])
        }

        startASequence()

        if !wasDropped {
            run.append(contentsOf: text[..<end])

            if ends {
                comeBetweenSequences(&pieces, &run)
            }
        }

        run.append(contentsOf: text[end...])
    }

    /// A terminal that read the run is between sequences. Where it was not sure to be
    /// before, the place is marked when that was asked for.
    mutating func comeBetweenSequences(_ pieces: inout [RelayPiece], _ run: inout [UInt8]) {
        let wasInASequence = !isBetweenSequences

        isBetweenSequences = true

        guard wasInASequence, marksTheEndOfASequence else {
            return
        }

        marksTheEndOfASequence = false
        graphics.anotherTerminalReads()

        if !run.isEmpty {
            pieces.append(.output(run))
            run.removeAll(keepingCapacity: true)
        }

        pieces.append(.betweenSequences)
    }

    /// Where in the text the string ends, right after the byte that ends it, or where a
    /// byte comes that may take a terminal anywhere, which `ends` says is no end. `nil`
    /// when the string goes on through all of it.
    private mutating func end(of kind: OpenString, in text: ArraySlice<UInt8>) -> (index: Int, ends: Bool)? {
        for index in text.indices {
            let byte = text[index]

            switch kind {
            case .command:
                if characterBytesToCome > 0, Self.continuations.contains(byte) {
                    characterBytesToCome -= 1

                    continue
                }

                if byte == Self.bell || byte == Self.cancel || byte == Self.substitute {
                    return (index + 1, true)
                }

                if Self.eightBitControls.contains(byte) {
                    return (index, false)
                }

                characterBytesToCome = Self.characterLength(startingWith: byte) - 1

            case .controlString:
                if byte == Self.substitute || byte == Self.stringTerminator {
                    return (index + 1, true)
                }

                if byte >= 0x80 {
                    return (index, false)
                }
            }
        }

        return nil
    }

    /// The kind of string a sequence that was handed on before its end opened, when its
    /// end can be told: not after a byte that may have taken a terminal anywhere.
    private static func openString(abandoning sequence: [UInt8]) -> OpenString? {
        guard sequence.count > 1, let last = sequence.last else {
            return nil
        }

        switch sequence[1] {
        // 0x9C that no character waited for may have ended the command or not.
        case UInt8(ascii: "]"):
            let mayHaveEnded = last == stringTerminator && bytesToCome(after: sequence.dropLast()) == 0

            return mayHaveEnded ? nil : .command

        case UInt8(ascii: "_"):
            return sequence.count == 2 ? .command : nil

        case UInt8(ascii: "P"):
            return sequence.contains { $0 >= 0x80 } ? nil : .controlString

        case UInt8(ascii: "^"), UInt8(ascii: "X"):
            return sequence.count == 2 ? .controlString : nil

        default:
            return nil
        }
    }
}
