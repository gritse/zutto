//
//  RecordedKey.swift
//  Zutto
//

import AppKit

/// What a key press does while a command's keys are recorded.
enum RecordedKey: Equatable {
    /// These are the keys.
    case stroke(KeyStroke)

    /// Delete by itself: the command is to have none.
    case clear

    /// Escape by itself: the keys stay as they are.
    case cancel

    /// Tab by itself goes on to the next field, as anywhere.
    case moveOn

    /// The press cannot be a command's: it is typing, it has no name in a `keybind`
    /// line, or it is one of the Mac's own.
    case refused

    init(_ event: NSEvent) {
        guard let stroke = KeyStroke(recording: event) else {
            self = .refused

            return
        }

        self = switch (stroke.key, stroke.modifiers) {
        case (.escape, []): .cancel
        case (.delete, []): .clear
        case (.tab, []), (.tab, .shift): .moveOn
        default: ConfigEdit.canBind(stroke) && !Self.ofTheMac.contains(stroke) ? .stroke(stroke) : .refused
        }
    }

    /// The keys of the menu items beside Zutto's commands, as its menu bar and the Apple
    /// menu have them on macOS 27.2. A command on one of them would take Copy or Quit away,
    /// or not work.
    private static let ofTheMac: Set<KeyStroke> = Set(
        [
            "cmd+q", "cmd+h", "cmd+alt+h", "cmd+m", "cmd+alt+m", "cmd+x", "cmd+c", "cmd+v", "cmd+a", "cmd+z", "cmd+shift+z",
            "cmd+ctrl+q", "cmd+shift+q", "cmd+alt+shift+q", "cmd+alt+escape", "cmd+alt+shift+escape",
        ].compactMap(KeyStroke.init(trigger:))
    )
}
