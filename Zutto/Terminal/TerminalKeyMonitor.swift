//
//  TerminalKeyMonitor.swift
//  Zutto
//

import AppKit
import SwiftTerm

/// Looks at every key press before the terminal with keyboard focus gets it.
enum TerminalKeyMonitor {
    /// Starts looking. Call once at launch.
    ///
    /// - Parameter perform: Does what the command on the keys does, and says whether the
    ///   keys are a command's (`WorkspacesStore.perform(_:)`).
    static func install(perform: @escaping (KeyStroke) -> Bool) {
        _ = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handle(event, perform: perform)
        }
    }

    /// It does seven things. Keys that the config gives to a command, without Command
    /// among them, do what it says: they win over the terminal, as in Ghostty, and AppKit
    /// finds no menu item by Option alone. A key typed in a tab that waits for its machine
    /// is refused with a beep. A key that types something is reported. A key that the
    /// config binds to text types that text into the shell, and the terminal never sees
    /// the key. Return is reported, because a command may have been entered. ⌃V in a tab
    /// on another machine, with an image on the pasteboard, is the window's
    /// (`ImagePasteTrigger`). And it makes `macos-option-as-alt` work per Option key:
    /// SwiftTerm has one switch for both Option keys and its key handling cannot be
    /// overridden, so the switch is set as each key press arrives.
    ///
    /// - Returns: The press, for the terminal, or `nil` when it is dealt with.
    static func handle(_ event: NSEvent, perform: (KeyStroke) -> Bool) -> NSEvent? {
        let stroke = KeyStroke(event: event)

        if let stroke, takesCommandKeys(event.window), perform(stroke) {
            return nil
        }

        guard let terminal = event.window?.firstResponder as? any TabTerminal, let config = terminal.config else {
            return event
        }

        // A key with Command is a menu command, not something typed.
        let isTyped = !event.modifierFlags.contains(.command)

        // A tab that waits for its machine takes no key: the person hears so.
        if isTyped, terminal.refusesTyping {
            NSSound.beep()

            return nil
        }

        if isTyped {
            terminal.keyPressed()
        }

        if let stroke, let text = config.keybindings.text(for: stroke) {
            terminal.send(txt: text)

            // Bound text can enter a command by itself, as `text:cd ~/src\r` does.
            if text.contains(where: \.isNewline) {
                terminal.returnPressed()
            }

            return nil
        }

        // ⌃V with an image on this Mac's pasteboard, in a tab on another machine,
        // is the window's to decide: it sends the image there where Claude Code
        // runs, which reads the clipboard of its own machine, and hands the key to
        // any other program.
        if Self.isControlV(event), terminal.sendPastedImages(from: .general, for: .controlV) {
            return nil
        }

        if stroke?.key == .enter {
            terminal.returnPressed()
        }

        let optionKeysDown = event.modifierFlags.rawValue & config.optionAsAltKeys

        // Option types nothing with Return, so it is Alt there whatever the config says.
        terminal.optionAsMetaKey = optionKeysDown != 0 || stroke?.key == .enter

        return event
    }

    /// Whether keys without Command are a command's in this window: in every window of the
    /// app, as the menu's are, but not in what belongs to one, as a sheet, and not where text
    /// is edited, as in the find bar, where Option types characters, or keys are recorded.
    private static func takesCommandKeys(_ window: NSWindow?) -> Bool {
        guard let window, !window.belongsToAnother else {
            return false
        }

        let isRecording = (window.firstResponder as? ShortcutRecorderButton)?.isRecording == true

        return !isRecording && !(window.firstResponder is NSText)
    }

    /// The key code of V where a US keyboard has it (`kVK_ANSI_V`). ⌃V is that key,
    /// whatever the layout types there: on a Cyrillic layout the key types `м`.
    static let vKeyCode: UInt16 = 0x09

    /// Whether the key is ⌃V, with no other modifier, by its key code.
    static func isControlV(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.control, .option, .shift, .command])

        return modifiers == .control && event.keyCode == vKeyCode
    }
}
