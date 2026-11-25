//
//  KeyAction.swift
//  Hangar
//

/// What a `keybind` line gives a key to do: the part after the `=`.
nonisolated enum KeyAction: Equatable, Sendable {
    /// Run a command of the app, as its menu item does.
    case command(AppCommand)

    /// Type this text into the shell that has keyboard focus.
    case text(String)

    /// Do nothing special: the key loses whatever it was bound to.
    case unbind

    /// Reads the action in Ghostty's form: a command name, `unbind`, or text to send
    /// as `text:…`, `esc:…` (Esc first) or `csi:…` (Esc and `[` first).
    init?(configName name: String) {
        if name == "unbind" {
            self = .unbind

            return
        }

        if let command = AppCommand(configName: name) {
            self = .command(command)

            return
        }

        let parts = name.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)

        guard parts.count == 2, let prefix = Self.prefixes[String(parts[0])],
              let text = Self.unescape(parts[1]), !text.isEmpty
        else {
            return nil
        }

        self = .text(prefix + text)
    }

    /// What each kind of text action sends ahead of its own text.
    private static let prefixes = ["text": "", "esc": "\u{1B}", "csi": "\u{1B}["]

    /// Turns the escapes Ghostty reads into the characters they stand for: `\n`, `\r`,
    /// `\t`, `\\`, `\'`, `\"`, `\xNN` and `\u{N}`. Any other escape makes the text unreadable.
    private static func unescape(_ text: Substring) -> String? {
        var result = ""
        var rest = text

        while let character = rest.popFirst() {
            guard character == "\\" else {
                result.append(character)

                continue
            }

            guard let escaped = escapedCharacter(from: &rest) else {
                return nil
            }

            result.append(escaped)
        }

        return result
    }

    /// Reads what follows a backslash, taking it off the front of `rest`.
    private static func escapedCharacter(from rest: inout Substring) -> Character? {
        switch rest.popFirst() {
        case "n": return "\n"
        case "r": return "\r"
        case "t": return "\t"
        case "\\": return "\\"
        case "'": return "'"
        case "\"": return "\""

        case "x":
            let digits = rest.prefix(2)

            rest = rest.dropFirst(2)

            return digits.count == 2 ? character(hex: digits) : nil

        case "u":
            guard rest.popFirst() == "{", let end = rest.firstIndex(of: "}") else {
                return nil
            }

            let digits = rest[..<end]

            rest = rest[rest.index(after: end)...]

            return character(hex: digits)

        default:
            return nil
        }
    }

    private static func character(hex digits: Substring) -> Character? {
        guard let value = UInt32(digits, radix: 16), let scalar = Unicode.Scalar(value) else {
            return nil
        }

        return Character(scalar)
    }
}
