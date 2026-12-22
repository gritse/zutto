//
//  Keybindings.swift
//  Zutto
//

import Foundation

/// What the keys do: the defaults, changed by the `keybind` lines of the config.
///
/// A line has Ghostty's form, `keys=action`. The action is one of three things:
///
/// - A command, as in `cmd+shift+n=new_workspace`. The line moves the command to those
///   keys, so a command has one key at a time, the one its menu item shows.
/// - Text to type into the shell, as in `cmd+backspace=text:\x15`. Several keys can
///   send the same text.
/// - `unbind`, which takes the keys away from whatever had them.
///
/// A key does one thing: giving it to an action takes it from the one that had it.
nonisolated struct Keybindings: Equatable, Sendable {
    /// What every key does before the config changes it, written the way the config writes it.
    private static let defaults = [
        "cmd+t=new_tab",
        "cmd+n=new_workspace",
        "cmd+shift+n=new_folder",
        "cmd+w=close_tab",
        "cmd+alt+w=close_workspace",
        "cmd+shift+w=close_window",
        "cmd+b=toggle_sidebar",
        "cmd+k=clear_screen",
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
        "cmd+shift+,=reload_config",
        "cmd+,=open_settings",

        // Splits, on Ghostty's keys.
        "cmd+d=new_split:right",
        "cmd+shift+d=new_split:down",
        "cmd+[=goto_split:previous",
        "cmd+]=goto_split:next",

        // Finding text in the terminal, on Ghostty's keys, which are the system's too.
        "cmd+f=start_search",
        "cmd+shift+f=end_search",
        "cmd+e=search_selection",
        "cmd+g=navigate_search:next",
        "cmd+shift+g=navigate_search:previous",

        // Editing the line in the shell, as Ghostty does it on the Mac: delete the
        // line, go to its start and end, and step back and forward by a word.
        "cmd+backspace=text:\\x15",
        "cmd+left=text:\\x01",
        "cmd+right=text:\\x05",
        "alt+left=esc:b",
        "alt+right=esc:f",
    ]

    private var strokes: [AppCommand: KeyStroke] = [:]
    private var texts: [KeyStroke: String] = [:]

    /// The lines that could not be read. They change nothing. A default that is
    /// mistyped ends up here too, where a test looks for it.
    private(set) var unreadable: [String] = []

    /// The defaults with `lines` applied in order, so a later line wins over an earlier one.
    init(lines: [String] = []) {
        for line in Self.defaults + lines {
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

    /// The keys that select the tab at a position in the strip, counted from 1: the keys
    /// of "go to tab N", or for the last tab without them, the keys of "last tab".
    func stroke(forTabAt position: Int, isLast: Bool) -> KeyStroke? {
        strokes[.goToTab(position)] ?? (isLast ? strokes[.lastTab] : nil)
    }

    /// The text a key press types into the shell, or `nil` when the keys are not bound to text.
    func text(for stroke: KeyStroke) -> String? {
        texts[stroke]
    }

    /// The command that is on the keys, or `nil` when none is.
    func command(on stroke: KeyStroke) -> AppCommand? {
        strokes.first { $0.value == stroke }?.key
    }

    /// Reads a line: the keys, and what they do. `nil` for one that cannot be read, which
    /// changes nothing.
    static func binding(of line: String) -> (stroke: KeyStroke, action: KeyAction)? {
        guard let (stroke, name) = parts(of: line), let action = KeyAction(configName: name) else {
            return nil
        }

        switch action {
        case .command where !stroke.hasCommandModifier, .text where stroke.isTyping: return nil
        default: return (stroke, action)
        }
    }

    /// Applies one line and says whether it could be read.
    @discardableResult
    private mutating func apply(_ line: String) -> Bool {
        guard let (stroke, action) = Self.binding(of: line) else {
            return false
        }

        switch action {
        case .command(let command):
            release(stroke)
            strokes[command] = stroke

        case .text(let text):
            release(stroke)
            texts[stroke] = text

        case .unbind:
            release(stroke)
        }

        return true
    }

    /// Splits a line into its keys and the name of its action, at the `=` between them:
    /// the first `=` that has readable keys in front of it.
    ///
    /// Both sides can hold a `=` of their own. The keys end in one in `cmd+==new_tab`,
    /// and text to type has one in `cmd+e=text:a=b`.
    private static func parts(of line: String) -> (stroke: KeyStroke, action: String)? {
        for index in line.indices where line[index] == "=" {
            guard let stroke = KeyStroke(trigger: String(line[..<index])) else {
                continue
            }

            let action = line[line.index(after: index)...].trimmingCharacters(in: .whitespaces)

            return (stroke, action)
        }

        return nil
    }

    /// A key does one thing: whatever had these keys loses them.
    private mutating func release(_ stroke: KeyStroke) {
        strokes = strokes.filter { $0.value != stroke }
        texts[stroke] = nil
    }
}
