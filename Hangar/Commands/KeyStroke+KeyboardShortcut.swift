//
//  KeyStroke+KeyboardShortcut.swift
//  Hangar
//

import SwiftUI

extension KeyStroke {
    /// The stroke in the form a SwiftUI menu item takes.
    var keyboardShortcut: KeyboardShortcut {
        KeyboardShortcut(key.keyEquivalent, modifiers: modifiers.eventModifiers)
    }
}

private extension Key {
    var keyEquivalent: KeyEquivalent {
        switch self {
        case .character(let character): KeyEquivalent(character)
        case .upArrow: .upArrow
        case .downArrow: .downArrow
        case .leftArrow: .leftArrow
        case .rightArrow: .rightArrow
        case .tab: .tab
        case .enter: .return
        case .escape: .escape
        case .space: .space
        case .delete: .delete
        }
    }
}

private extension KeyStroke.Modifiers {
    var eventModifiers: EventModifiers {
        var modifiers: EventModifiers = []

        if contains(.command) {
            modifiers.insert(.command)
        }

        if contains(.shift) {
            modifiers.insert(.shift)
        }

        if contains(.control) {
            modifiers.insert(.control)
        }

        if contains(.option) {
            modifiers.insert(.option)
        }

        return modifiers
    }
}
