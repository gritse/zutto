//
//  Keybindings.swift
//  Hangar
//

import Foundation

/// Which key each command is on: the defaults, changed by the `keybind` lines of the config.
///
/// A line has Ghostty's form, `keys=command`, for example `cmd+shift+n=new_workspace`.
/// It moves the command to those keys, so a command has one key at a time, the one its
/// menu item shows. `keys=unbind` takes the keys away from whatever command had them.
nonisolated struct Keybindings: Equatable, Sendable {
    /// The keys of every command, written the way the config writes them.
    private static let defaults = [
        "cmd+t=new_tab",
        "cmd+n=new_workspace",
        "cmd+w=close_tab",
        "cmd+alt+w=close_workspace",
        "cmd+shift+w=close_window",
        "cmd+b=toggle_sidebar",
        "cmd+shift+]=next_tab",
        "cmd+shift+[=previous_tab",
        "cmd+1=goto_tab:1",
        "cmd+2=goto_tab:2",
        "cmd+3=goto_tab:3",
        "cmd+4=goto_tab:4",
        "cmd+5=goto_tab:5",
        "cmd+6=goto_tab:6",
        "cmd+7=goto_tab:7",
        "cmd+8=goto_tab:8",
        "cmd+9=last_tab",
        "cmd+alt+down=next_workspace",
        "cmd+alt+up=previous_workspace",
    ]

    private var strokes: [AppCommand: KeyStroke] = [:]

    /// The lines that could not be read. They change nothing.
    private(set) var unreadable: [String] = []

    /// The defaults with `lines` applied in order, so a later line wins over an earlier one.
    init(lines: [String] = []) {
        for line in Self.defaults {
            apply(line)
        }

        for line in lines {
            let wasRead = apply(line)

            if !wasRead {
                unreadable.append(line)
            }
        }
    }

    /// The keys of a command, or `nil` when it has none.
    subscript(command: AppCommand) -> KeyStroke? {
        strokes[command]
    }

    /// Applies one line and says whether it could be read.
    @discardableResult
    private mutating func apply(_ line: String) -> Bool {
        // The keys can hold a `=` themselves, as in `cmd+==…`. A command name cannot.
        guard let separator = line.lastIndex(of: "="),
              let stroke = KeyStroke(trigger: String(line[..<separator]))
        else {
            return false
        }

        let name = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)

        guard name == "unbind" || AppCommand(configName: name) != nil else {
            return false
        }

        // A key does one thing: whatever command had these keys loses them.
        strokes = strokes.filter { $0.value != stroke }

        if let command = AppCommand(configName: name) {
            strokes[command] = stroke
        }

        return true
    }
}
