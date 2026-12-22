//
//  Key.swift
//  Zutto
//

/// A key on the keyboard, as a `keybind` line in the config names it.
nonisolated enum Key: Hashable, Sendable {
    /// A key that types a character: a letter, a digit or a punctuation mark.
    case character(Character)

    case upArrow
    case downArrow
    case leftArrow
    case rightArrow
    case tab
    case enter
    case escape
    case space
    case delete

    /// Reads a key name in lowercase: a single character, or one of Ghostty's names
    /// such as `arrow_up`, `digit_1` and `bracket_left`.
    init?(configName name: String) {
        if let key = Self.named[name] {
            self = key

            return
        }

        // `digit_1` and `key_a` are the long names of the keys that type `1` and `a`.
        let character = name.hasPrefix("digit_") || name.hasPrefix("key_")
            ? name.split(separator: "_").last.map(String.init) ?? name
            : name

        guard character.count == 1, let character = character.first else {
            return nil
        }

        self = .character(character)
    }

    /// The name a `keybind` line gives the key.
    var configName: String {
        switch self {
        case .character(let character): String(character)
        case .upArrow: "up"
        case .downArrow: "down"
        case .leftArrow: "left"
        case .rightArrow: "right"
        case .tab: "tab"
        case .enter: "enter"
        case .escape: "escape"
        case .space: "space"
        case .delete: "backspace"
        }
    }

    private static let named: [String: Key] = [
        "up": .upArrow,
        "arrow_up": .upArrow,
        "down": .downArrow,
        "arrow_down": .downArrow,
        "left": .leftArrow,
        "arrow_left": .leftArrow,
        "right": .rightArrow,
        "arrow_right": .rightArrow,
        "tab": .tab,
        "enter": .enter,
        "return": .enter,
        "escape": .escape,
        "space": .space,
        "backspace": .delete,
        "delete": .delete,
        "bracket_left": .character("["),
        "bracket_right": .character("]"),
        "minus": .character("-"),
        "equal": .character("="),
        "comma": .character(","),
        "period": .character("."),
        "slash": .character("/"),
        "backslash": .character("\\"),
        "semicolon": .character(";"),
        "quote": .character("'"),
        "backquote": .character("`"),
    ]
}
