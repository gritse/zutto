//
//  PhoneTerminalView+Keys.swift
//  ZuttoTerminal
//

#if os(iOS)

internal import SwiftTerm
internal import UIKit
internal import ZuttoEngine

// A key of a screen's own buttons, sent through the view as the system's keyboard
// sends one: the view knows what the program asked for, as the cursor keys of an
// editor, and what was sent ends where everything typed does.

extension PhoneTerminalView {
    func press(_ key: TerminalInput, with held: KeyModifiers) {
        var modifiers = held

        // `ctrl` that is held for one key counts for a key that types nothing too,
        // and is used up by it. A character's goes the view's own way.
        if controlModifier, !key.typesACharacter {
            modifiers.insert(.control)
            controlModifier = false
        }

        switch key {
        case .character(let character):
            type(character, with: modifiers)

        // Return and Backspace go the keyboard's own way.
        case .enter:
            insertText("\n")

        case .backspace:
            deleteBackward()

        // The plain bytes, in every mode: a program that asked for every key as an
        // escape code under the Kitty protocol gets `esc` and `tab` as these all the
        // same, until the keys go through the terminal library's call for one.
        case .escape:
            send(EscapeSequences.cmdEsc)

        case .tab:
            send(modifiers.contains(.shift) ? EscapeSequences.cmdBackTab : EscapeSequences.cmdTab)

        case .delete:
            send(EscapeSequences.cmdDelKey)

        case .pageUp:
            send(EscapeSequences.cmdPageUp)

        case .pageDown:
            send(EscapeSequences.cmdPageDown)

        case .up, .down, .left, .right, .home, .end:
            move(key, with: modifiers)
        }
    }

    /// A character, with `ctrl` as the view's own `ctrl` for one key, and `option`
    /// as the escape before it. With both, the view's own way sends the control
    /// character alone outside the Kitty protocol, and leaves `option` held: it is
    /// let go here, or the next key would take it.
    private func type(_ character: Character, with modifiers: KeyModifiers) {
        let text = modifiers.contains(.shift) ? String(character).uppercased() : String(character)

        if modifiers.contains(.control) {
            controlModifier = true
        }

        if modifiers.contains(.option) {
            metaModifier = true
        }

        insertText(text)

        if metaModifier {
            metaModifier = false
        }
    }

    /// A key that moves the cursor: plain, as the program's mode of the cursor keys
    /// has it, and with modifiers as xterm writes them.
    private func move(_ key: TerminalInput, with modifiers: KeyModifiers) {
        guard !modifiers.isEmpty else {
            switch key {
            case .up: sendKeyUp()
            case .down: sendKeyDown()
            case .left: sendKeyLeft()
            case .right: sendKeyRight()
            case .home: sendKeyHome()
            case .end: sendKeyEnd()
            case .escape, .tab, .enter, .backspace, .delete, .pageUp, .pageDown, .character: break
            }

            return
        }

        let letter: String

        switch key {
        case .up: letter = "A"
        case .down: letter = "B"
        case .right: letter = "C"
        case .left: letter = "D"
        case .home: letter = "H"
        case .end: letter = "F"
        case .escape, .tab, .enter, .backspace, .delete, .pageUp, .pageDown, .character: return
        }

        // 1 and shift 1, option 2, control 4, as xterm counts them.
        let code = 1 + (modifiers.contains(.shift) ? 1 : 0) + (modifiers.contains(.option) ? 2 : 0) + (modifiers.contains(.control) ? 4 : 0)

        send(txt: "\u{1B}[1;\(code)\(letter)")
    }
}

extension TerminalInput {
    /// Whether the key types text, through the view's own way of taking text.
    fileprivate var typesACharacter: Bool {
        switch self {
        case .character, .enter: true
        case .escape, .tab, .backspace, .delete, .up, .down, .left, .right, .home, .end, .pageUp, .pageDown: false
        }
    }
}

#endif
