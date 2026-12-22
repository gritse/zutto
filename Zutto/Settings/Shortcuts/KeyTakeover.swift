//
//  KeyTakeover.swift
//  Zutto
//

import Foundation

/// The question whether a command takes keys that do something else.
nonisolated struct KeyTakeover: Equatable, Sendable {
    let stroke: KeyStroke

    /// The command that would get them.
    let command: AppCommand

    /// The command that has them, or `nil` when they type text into the terminal.
    let owner: AppCommand?

    /// `nil` when nothing else is on the keys.
    init?(of stroke: KeyStroke, for command: AppCommand, in keybindings: Keybindings) {
        let owner = keybindings.command(on: stroke)

        guard owner != command, owner != nil || keybindings.text(for: stroke) != nil else {
            return nil
        }

        self.stroke = stroke
        self.command = command
        self.owner = owner
    }

    var title: String {
        guard let owner else {
            return String(localized: "\(stroke.symbols) types text into the terminal")
        }

        return String(localized: "\(stroke.symbols) is used for “\(String(localized: owner.title))”")
    }

    var message: String {
        String(localized: "Do you want to use it for “\(String(localized: command.title))” instead?")
    }
}
