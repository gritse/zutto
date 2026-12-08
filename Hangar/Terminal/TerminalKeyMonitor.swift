//
//  TerminalKeyMonitor.swift
//  Hangar
//

import AppKit
import SwiftTerm

/// Looks at every key press before the terminal with keyboard focus gets it.
enum TerminalKeyMonitor {
    /// Starts looking. Call once at launch.
    ///
    /// It does five things. A key typed in a tab that waits for its Mac is refused
    /// with a beep. A key that types something is reported. A key that the
    /// config binds to text types that text into the shell, and the terminal never sees
    /// the key. Return is reported, because a command may have been entered. And it
    /// makes `macos-option-as-alt` work per Option key: SwiftTerm has one switch for
    /// both Option keys and its key handling cannot be overridden, so the switch is set
    /// as each key press arrives.
    static func install() {
        _ = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let terminal = event.window?.firstResponder as? any TabTerminal, let config = terminal.config else {
                return event
            }

            // A key with Command is a menu command, not something typed.
            let isTyped = !event.modifierFlags.contains(.command)

            // A tab that waits for its Mac takes no key: the person hears so.
            if isTyped, terminal.refusesTyping {
                NSSound.beep()

                return nil
            }

            if isTyped {
                terminal.keyPressed()
            }

            let stroke = KeyStroke(event: event)

            if let stroke, let text = config.keybindings.text(for: stroke) {
                terminal.send(txt: text)

                // Bound text can enter a command by itself, as `text:cd ~/src\r` does.
                if text.contains(where: \.isNewline) {
                    terminal.returnPressed()
                }

                return nil
            }

            if stroke?.key == .enter {
                terminal.returnPressed()
            }

            let optionKeysDown = event.modifierFlags.rawValue & config.optionAsAltKeys

            terminal.optionAsMetaKey = optionKeysDown != 0

            return event
        }
    }
}
