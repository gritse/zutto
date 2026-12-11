//
//  RelayModes.swift
//  Zutto
//

import SwiftTerm

/// The modes of a terminal that a paint carries over, as the terminal itself says them
/// when it is asked: with DECRQM for each mode, and DECRQSS for the shape of the cursor
/// and whether new characters are protected.
/// The kitty keyboard flags are read with the rest of what each screen keeps
/// (`TerminalRestorableState`), as a stack for each screen.
///
/// The terminal is asked, and not read, because SwiftTerm lets only seven of these be
/// read (`TerminalInputStateSnapshot`), and not, for one, how the mouse is reported.
///
/// A paint sets only what differs from a terminal that was just made. So what a program
/// never touched stays as the window's terminal has it: the blinking of the cursor and
/// its shape are the person's settings there.
nonisolated struct RelayModes: Equatable, Sendable {
    /// The private modes that are asked for.
    ///
    /// Left out on purpose: 2026, which would hold a fresh terminal's display back until
    /// the program ends a frame it began before; 3, which resizes; and 47, 1047 and 1049,
    /// the alternate screen, which the paint enters where its contents go.
    static let privateModes = [
        1, 5, 6, 7, 9, 12, 25, 45, 66, 67, 69, 95, 1000, 1002, 1003, 1004, 1005, 1006, 1007, 1015, 1016, 1045,
        2004, 2031, 2033, 2048,
    ]

    /// The ANSI modes that are asked for: insert mode, and line feed as new line.
    static let ansiModes = [4, 20]

    /// Left and right margins, DECLRMM, which the paint sets with the margins.
    static let marginMode = 69

    /// Wrapping at the end of a row, DECAWM.
    static let wraparoundMode = 7

    /// Places counted from the margins, DECOM.
    static let originMode = 6

    /// Which private modes are set. A mode the terminal did not answer for is not in it.
    var privateModes: [Int: Bool] = [:]

    /// Which ANSI modes are set.
    var ansiModes: [Int: Bool] = [:]

    /// The shape of the cursor, as DECSCUSR numbers it, or `nil` when the terminal did
    /// not say.
    var cursorStyle: Int?

    /// Whether new characters are protected (DECSCA), or `nil` when the terminal did not
    /// say. Protection that SPA set is told the same, and painted as DECSCA's.
    var characterProtection: Bool?

    /// The modes of a terminal that was just made.
    static let pristine: RelayModes = {
        let host = RelayScreenHost()
        let terminal = Terminal(delegate: host, options: TerminalOptions.default)

        return RelayModes { bytes in
            terminal.feed(byteArray: bytes)

            return host.takeSent()
        }
    }()

    /// Asks a terminal for its modes.
    ///
    /// - Parameter ask: Gives the terminal bytes to read, and returns what it sent back.
    ///   The terminal has to be between sequences.
    init(asking ask: ([UInt8]) -> [UInt8]) {
        for mode in Self.privateModes {
            privateModes[mode] = Self.isSet(ask(Array("\u{1B}[?\(mode)$p".utf8)))
        }

        for mode in Self.ansiModes {
            ansiModes[mode] = Self.isSet(ask(Array("\u{1B}[\(mode)$p".utf8)))
        }

        cursorStyle = Self.number(in: ask(Array("\u{1B}P$q q\u{1B}\\".utf8)), after: UInt8(ascii: "r"))
        characterProtection = Self.number(in: ask(Array("\u{1B}P$q\"q\u{1B}\\".utf8)), after: UInt8(ascii: "r")).map { $0 == 1 }
    }

    /// Whether a private mode is set. A mode the terminal did not answer for is not.
    func isSet(_ mode: Int) -> Bool {
        privateModes[mode] ?? false
    }

    /// The sequences that take a terminal that was just made to these modes, but for
    /// the margin mode. A mode that is as in such a terminal gets none.
    var sequences: String {
        var sequences = ""

        for mode in Self.privateModes where mode != Self.marginMode {
            if let isSet = privateModes[mode], isSet != Self.pristine.privateModes[mode] {
                sequences += "\u{1B}[?\(mode)\(isSet ? "h" : "l")"
            }
        }

        for mode in Self.ansiModes {
            if let isSet = ansiModes[mode], isSet != Self.pristine.ansiModes[mode] {
                sequences += "\u{1B}[\(mode)\(isSet ? "h" : "l")"
            }
        }

        if let cursorStyle, cursorStyle != Self.pristine.cursorStyle {
            sequences += "\u{1B}[\(cursorStyle) q"
        }

        if characterProtection == true {
            sequences += "\u{1B}[1\"q"
        }

        return sequences
    }

    /// What a DECRQM answer, `CSI ? mode ; value $ y`, says: 1 and 3 are set, 2 and 4
    /// reset. `nil` for a mode the terminal does not know, and without an answer.
    private static func isSet(_ answer: [UInt8]) -> Bool? {
        switch number(in: answer, after: UInt8(ascii: ";")) {
        case 1, 3: true
        case 2, 4: false
        default: nil
        }
    }

    /// The number that follows the last `mark` in an answer.
    private static func number(in answer: [UInt8], after mark: UInt8) -> Int? {
        guard let position = answer.lastIndex(of: mark) else {
            return nil
        }

        let digits = answer[(position + 1)...].prefix { $0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9") }

        return Int(String(decoding: digits, as: UTF8.self))
    }
}
