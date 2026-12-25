//
//  TerminalInput.swift
//  ZuttoEngine
//

/// A key a screen's own buttons send, as `TabTerminal.press` takes it. It is encoded as the program asked for it, as
/// a hardware keyboard's is: `esc` is one byte for a shell and an escape code for a program that asked for every
/// key as one, and `.enter` with `.shift` is a new line in a program that knows it.
///
/// `.pageUp` and `.pageDown` without a modifier scroll what the terminal shows of a shell's own screen, as a
/// keyboard's do, and are sent to a program that has the whole screen. Scrolling is no typing: it works while
/// the tab takes no input too, is not counted, and leaves nothing in doubt.
public nonisolated enum TerminalInput: Hashable, Sendable {
    case escape, tab, enter, backspace, delete, up, down, left, right, home, end, pageUp, pageDown

    /// A key that types a character. With modifiers: `.character("c"), with: .control`.
    case character(Character)
}
