//
//  KeyStroke+Symbols.swift
//  Hangar
//

nonisolated extension KeyStroke {
    /// The stroke as the Mac writes it, for example `⇧⌘]`: the modifiers in the order
    /// menus show them, then the key.
    var symbols: String {
        var symbols = ""

        if modifiers.contains(.control) {
            symbols += "⌃"
        }

        if modifiers.contains(.option) {
            symbols += "⌥"
        }

        if modifiers.contains(.shift) {
            symbols += "⇧"
        }

        if modifiers.contains(.command) {
            symbols += "⌘"
        }

        return symbols + key.symbol
    }
}

private nonisolated extension Key {
    var symbol: String {
        switch self {
        case .character(let character): character.uppercased()
        case .upArrow: "↑"
        case .downArrow: "↓"
        case .leftArrow: "←"
        case .rightArrow: "→"
        case .tab: "⇥"
        case .enter: "↩"
        case .escape: "⎋"
        case .space: "␣"
        case .delete: "⌫"
        }
    }
}
