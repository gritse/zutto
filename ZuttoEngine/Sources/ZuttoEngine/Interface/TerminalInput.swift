//
//  TerminalInput.swift
//  ZuttoEngine
//

/// A key a screen's own buttons send, as `TabTerminal.press` takes it.
public nonisolated enum TerminalInput: Hashable, Sendable {
    case escape, tab, enter, backspace, delete, up, down, left, right, home, end, pageUp, pageDown

    /// A key that types a character. With modifiers: `.character("c"), with: .control`.
    case character(Character)
}
