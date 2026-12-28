//
//  RowKey.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A key of the row above the keyboard: one the iPhone's keyboard does not have, or has only
/// behind another layer.
enum RowKey: Hashable, CaseIterable {
    case escape, interrupt, control, option, shift, tab
    case slash, bar, tilde, dash
    case home, end, pageUp, pageDown

    /// The modifier it holds for the next key; `nil` for one that is pressed itself.
    var modifier: KeyModifiers? {
        switch self {
        case .control: .control
        case .option: .option
        case .shift: .shift
        default: nil
        }
    }

    /// Its symbol; `nil` for one that shows a text.
    var symbol: String? {
        switch self {
        case .escape: "escape"
        case .control: "control"
        case .option: "option"
        case .shift: "shift"
        case .tab: "arrow.right.to.line"
        case .interrupt, .slash, .bar, .tilde, .dash, .home, .end, .pageUp, .pageDown: nil
        }
    }

    /// What stands on it, as on a keyboard's; empty for one with a symbol.
    var text: String {
        switch self {
        // As a terminal prints it.
        case .interrupt: "^C"
        case .slash: "/"
        case .bar: "|"
        case .tilde: "~"
        case .dash: "-"
        case .home: "home"
        case .end: "end"
        case .pageUp: "pgup"
        case .pageDown: "pgdn"
        case .escape, .control, .option, .shift, .tab: ""
        }
    }

    /// For VoiceOver.
    var name: LocalizedStringResource {
        switch self {
        case .escape: "Escape"
        case .interrupt: "Control C"
        case .control: "Control"
        case .option: "Option"
        case .shift: "Shift"
        case .tab: "Tab"
        case .slash: "Slash"
        case .bar: "Vertical Bar"
        case .tilde: "Tilde"
        case .dash: "Dash"
        case .home: "Home"
        case .end: "End"
        case .pageUp: "Page Up"
        case .pageDown: "Page Down"
        }
    }

    /// Presses it: a modifier is held for the next key, whichever keyboard that comes from,
    /// or let go when it was held.
    ///
    /// - Returns: Whether it counted: `false` for a key the terminal refused.
    @MainActor @discardableResult
    func press(in terminal: TabTerminal) -> Bool {
        if let modifier {
            let before = terminal.heldModifiers

            terminal.heldModifiers.formSymmetricDifference(modifier)

            return terminal.heldModifiers != before
        }

        return switch self {
        case .escape: terminal.press(.escape)
        case .interrupt: terminal.press(.character("c"), with: .control)
        case .tab: terminal.press(.tab)
        case .home: terminal.press(.home)
        case .end: terminal.press(.end)
        case .pageUp: terminal.press(.pageUp)
        case .pageDown: terminal.press(.pageDown)
        case .slash, .bar, .tilde, .dash: terminal.type(text)
        case .control, .option, .shift: true
        }
    }
}
