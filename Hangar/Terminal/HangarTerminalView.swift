//
//  HangarTerminalView.swift
//  Hangar
//

import AppKit
import SwiftTerm

/// The terminal view: takes keyboard focus as soon as it lands in a window and
/// restyles itself whenever its config changes.
final class HangarTerminalView: LocalProcessTerminalView {
    /// The tab this terminal belongs to.
    var tabID: WorkspaceTab.ID?

    /// Called when Return is pressed in the terminal: a command may have been entered.
    var returnPressed: () -> Void = {}

    /// Whether a key was pressed in the terminal since it was created. A command the
    /// app means to enter for the person is not entered on top of what they typed.
    var keyWasPressed = false

    /// When the terminal's shell was started, to tell how long it ran when it ends.
    var shellStartedAt: ContinuousClock.Instant?

    var config: Config? {
        didSet {
            guard let config, config != oldValue else {
                return
            }

            apply(config)
        }
    }

    /// Looks at every key press before the terminal with keyboard focus gets it. Call
    /// once at launch.
    ///
    /// It does three things. A key that the config binds to text types that text into
    /// the shell, and the terminal never sees the key. Return is reported, because a
    /// command may have been entered. And it makes `macos-option-as-alt` work per Option
    /// key: SwiftTerm has one switch for both Option keys and its key handling cannot
    /// be overridden, so the switch is set as each key press arrives.
    static func installKeyMonitor() {
        _ = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let terminal = event.window?.firstResponder as? HangarTerminalView, let config = terminal.config else {
                return event
            }

            // A key with Command is a menu command, not something typed.
            if !event.modifierFlags.contains(.command) {
                terminal.keyWasPressed = true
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

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        window?.makeFirstResponder(self)
    }

    private func apply(_ config: Config) {
        font = config.font
        fontSmoothing = config.fontThicken

        // Scrolling and the pointer work as in Ghostty. On a Retina display Ghostty's
        // trackpad distance equals SwiftTerm's at the same multiplier: Ghostty doubles the
        // trackpad's points but divides them by a cell height in pixels.
        scrollSensitivity = config.scrollMultiplier.precision
        discreteScrollMultiplier = config.scrollMultiplier.discrete
        limitsWheelReports = false
        pointsWithArrowWhileReportingMouse = true

        // Every color is set even when the config leaves it out, so nothing is
        // left over from the previous theme after a light/dark switch.
        installColors(config.palette)
        nativeBackgroundColor = config.background
        nativeForegroundColor = config.foreground
        caretColor = config.cursorColor ?? config.foreground
        caretTextColor = config.cursorText ?? config.background
        selectedTextBackgroundColor = config.selectionBackground ?? .selectedTextBackgroundColor
        selectedTextForegroundColor = config.selectionForeground ?? config.foreground
    }
}
