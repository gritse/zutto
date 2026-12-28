//
//  DemoLine.swift
//  ZuttoEngine
//

/// The line that is being typed in a demo's terminal.
nonisolated struct DemoLine {
    enum Entry: Equatable {
        /// Return, with what stood there.
        case line(String)

        /// Control-C.
        case interrupt
    }

    private(set) var text = ""

    /// Whether what comes is a paste, whose lines are one: the terminal says where it begins and
    /// ends (`DemoRow.screen` asks for that).
    private var isPasted = false

    /// Takes what was typed or pasted: text is added, Backspace takes a character back and
    /// Control-U all of them, and what another key sends is passed over.
    ///
    /// - Returns: What was entered with it, in order.
    mutating func type(_ bytes: ArraySlice<UInt8>) -> [Entry] {
        var entries: [Entry] = []
        var scalars = String(decoding: bytes, as: UTF8.self).unicodeScalars[...]

        while let scalar = scalars.popFirst() {
            switch scalar {
            case "\r" where isPasted, "\n" where isPasted:
                text += " "

            case "\r", "\n":
                entries.append(.line(text))
                text = ""

            case "\u{03}":
                entries.append(.interrupt)
                text = ""

            case "\u{15}":
                text = ""

            case "\u{7F}", "\u{08}":
                _ = text.popLast()

            case "\u{1B}":
                switch Self.sequence(&scalars) {
                case "[200~": isPasted = true
                case "[201~": isPasted = false
                default: break
                }

            default:
                if scalar.value >= 0x20 {
                    text.unicodeScalars.append(scalar)
                }
            }
        }

        return entries
    }

    /// The rest of a sequence that began with an escape: `[ … letter`, `O letter`, or one key with Option.
    private static func sequence(_ scalars: inout Substring.UnicodeScalarView) -> String {
        guard let kind = scalars.popFirst() else {
            return ""
        }

        var sequence = String(kind)

        guard kind == "[" || kind == "O" else {
            return sequence
        }

        while let scalar = scalars.popFirst() {
            sequence.unicodeScalars.append(scalar)

            if (0x40...0x7E).contains(scalar.value) {
                break
            }
        }

        return sequence
    }
}
