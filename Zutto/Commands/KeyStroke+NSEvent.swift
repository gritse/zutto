//
//  KeyStroke+NSEvent.swift
//  Zutto
//

import AppKit
import Carbon.HIToolbox

extension KeyStroke {
    /// The stroke of a key press, to look up what the key is bound to. `nil` for a key
    /// press that names no key, such as a dead key.
    init?(event: NSEvent) {
        self.init(event: event, layoutModifiers: [])
    }

    /// The stroke of a key press that is recorded for a command. With Command, a layout of
    /// other letters, as the Russian one, gives the Latin letter that is on the key, which
    /// is the one a menu item is found by. `nil` also for a key without a name in a
    /// `keybind` line, as F5 and Home are.
    init?(recording event: NSEvent) {
        self.init(event: event, layoutModifiers: event.modifierFlags.contains(.command) ? .command : [])

        guard case .character(let character) = key else {
            return
        }

        // AppKit has a character of its own for each key that types none.
        guard character.unicodeScalars.allSatisfy({ ![.privateUse, .control].contains($0.properties.generalCategory) }) else {
            return nil
        }
    }

    private init?(event: NSEvent, layoutModifiers: NSEvent.ModifierFlags) {
        guard let key = Key(event: event, modifiers: layoutModifiers) else {
            return nil
        }

        var modifiers: Modifiers = []

        if event.modifierFlags.contains(.command) {
            modifiers.insert(.command)
        }

        if event.modifierFlags.contains(.shift) {
            modifiers.insert(.shift)
        }

        if event.modifierFlags.contains(.control) {
            modifiers.insert(.control)
        }

        if event.modifierFlags.contains(.option) {
            modifiers.insert(.option)
        }

        self.init(key, modifiers: modifiers)
    }
}

private extension Key {
    /// The key that was pressed. Named keys are told by their place on the keyboard;
    /// any other key by the character it gives with no modifier held but those given, in
    /// the current keyboard layout, so that ⇧] is `]` and ⌥B is `b`.
    init?(event: NSEvent, modifiers: NSEvent.ModifierFlags) {
        if let key = Self.named[Int(event.keyCode)] {
            self = key

            return
        }

        guard let character = event.characters(byApplyingModifiers: modifiers)?.lowercased().first else {
            return nil
        }

        self = .character(character)
    }

    private static let named: [Int: Key] = [
        kVK_UpArrow: .upArrow,
        kVK_DownArrow: .downArrow,
        kVK_LeftArrow: .leftArrow,
        kVK_RightArrow: .rightArrow,
        kVK_Tab: .tab,
        kVK_Return: .enter,
        kVK_ANSI_KeypadEnter: .enter,
        kVK_Escape: .escape,
        kVK_Space: .space,
        kVK_Delete: .delete,
    ]
}
