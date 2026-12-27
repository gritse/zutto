//
//  PhoneTerminalView+Keys.swift
//  ZuttoTerminal
//

#if os(iOS)

internal import Foundation
internal import SwiftTerm
internal import UIKit
internal import ZuttoEngine

// A key of a screen's own buttons, sent through the view as a hardware keyboard
// sends one: the view knows what the program asked for, as the cursor keys of an
// editor or every key as an escape code, and what was sent ends where everything
// typed does.

extension PhoneTerminalView {
    /// Presses a key of a screen's own row.
    ///
    /// A key that types nothing goes through the terminal library's call for one,
    /// which encodes it as the program asked, with the modifiers held. What
    /// is held in the view for one key counts for it too, and is used up by it: the
    /// view has no key row of the library's, so its own `ctrl` is the one that
    /// counts there. A page key alone scrolls what the view shows of a shell's own
    /// screen and sends nothing.
    ///
    /// A word that the input system is composing is ended first, whatever the key:
    /// a hardware keyboard's key would go to the input system, which this one
    /// cannot, and the library's call sends nothing while a word is composed. What
    /// was composed so far is taken as typed, and the key follows it; so Backspace
    /// takes back the last of what was composed, and never what the program had
    /// before, and `ctrl` with a character comes after the word. Escape alone drops
    /// the word and sends nothing more, as a person expects of an input method.
    func press(_ key: TerminalInput, with held: KeyModifiers) {
        asOneKey {
            send(key, with: held)
        }
    }

    /// The modifiers held for the next key: `ctrl` and `option` are SwiftTerm's, `shift`
    /// is this view's.
    var heldModifiers: KeyModifiers {
        get {
            var held: KeyModifiers = []

            if controlModifier {
                held.insert(.control)
            }

            if metaModifier {
                held.insert(.option)
            }

            if shiftModifier {
                held.insert(.shift)
            }

            return held
        }

        set {
            controlModifier = newValue.contains(.control)
            metaModifier = newValue.contains(.option)
            shiftModifier = newValue.contains(.shift)
        }
    }

    private func send(_ key: TerminalInput, with held: KeyModifiers) {
        if case .character(let character) = key {
            endComposition(typingIt: true)
            type(character, with: held)

            return
        }

        guard let functional = FunctionalKey(key) else {
            return
        }

        if isComposing {
            endComposition(typingIt: key != .escape)

            if key == .escape {
                return
            }
        }

        let held = shiftModifier ? held.union(.shift) : held

        shiftModifier = false
        press(functional, modifiers: KittyKeyboardModifiers(held))
    }

    /// Types text of a screen's row, as "/" or "~": after a word that the input
    /// system composes, which is typed first as far as it went. The system's own
    /// keyboard does not come this way: what it inserts is the word.
    func type(_ text: String) {
        endComposition(typingIt: true)
        insertText(text)
    }

    /// Whether the input system composes a word in the view.
    var isComposing: Bool {
        markedTextRange != nil
    }

    /// Ends the word the input system composes: typed as far as it went, or
    /// dropped. What is held is not for the word, which is typed as it is, but for the
    /// key that follows it: it is put aside meanwhile, without a word to whoever hears
    /// that a key used it up.
    func endComposition(typingIt: Bool) {
        guard isComposing else {
            return
        }

        if !typingIt {
            setMarkedText("", selectedRange: NSRange(location: 0, length: 0))
        }

        let held = heldModifiers

        isPuttingHeldAside = true
        heldModifiers = []
        unmarkText()
        heldModifiers = held
        isPuttingHeldAside = false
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
}

extension TerminalView.FunctionalKey {
    /// The library's key for one of a screen's, or `nil` for a character.
    fileprivate init?(_ key: TerminalInput) {
        switch key {
        case .escape: self = .escape
        case .tab: self = .tab
        case .enter: self = .enter
        case .backspace: self = .backspace
        case .delete: self = .delete
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .home: self = .home
        case .end: self = .end
        case .pageUp: self = .pageUp
        case .pageDown: self = .pageDown
        case .character: return nil
        }
    }
}

extension KittyKeyboardModifiers {
    /// The modifiers of a screen's key as the library takes them.
    fileprivate init(_ held: KeyModifiers) {
        self = []

        if held.contains(.shift) {
            insert(.shift)
        }

        if held.contains(.option) {
            insert(.alt)
        }

        if held.contains(.control) {
            insert(.ctrl)
        }
    }
}

#endif
