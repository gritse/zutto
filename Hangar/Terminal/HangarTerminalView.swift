//
//  HangarTerminalView.swift
//  Hangar
//

import AppKit
import os
import SwiftTerm

/// The terminal view: takes keyboard focus as soon as it lands in a window and
/// restyles itself whenever its config changes.
final class HangarTerminalView: LocalProcessTerminalView {
    private static let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Terminal")

    /// Called when a key is pressed in the terminal that types something. A key with
    /// Command is a menu command, and is not reported.
    var keyPressed: () -> Void = {}

    /// Called when Return is pressed in the terminal: a command may have been entered.
    var returnPressed: () -> Void = {}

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
    /// It does four things. A key that types something is reported. A key that the
    /// config binds to text types that text into the shell, and the terminal never sees
    /// the key. Return is reported, because a command may have been entered. And it
    /// makes `macos-option-as-alt` work per Option key: SwiftTerm has one switch for
    /// both Option keys and its key handling cannot be overridden, so the switch is set
    /// as each key press arrives.
    static func installKeyMonitor() {
        _ = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let terminal = event.window?.firstResponder as? HangarTerminalView, let config = terminal.config else {
                return event
            }

            // A key with Command is a menu command, not something typed.
            if !event.modifierFlags.contains(.command) {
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

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        window?.makeFirstResponder(self)

        applyRenderer()
    }

    /// The system colors a config falls back to follow the appearance, but SwiftTerm keeps
    /// a fixed value of each, taken when it is set. Without a theme for each appearance the
    /// config is the same in both, so nothing else sets them again after a switch.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()

        guard let config else {
            return
        }

        applyColors(config)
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

        applyColors(config)
        applyRenderer()
    }

    /// Draws with Metal or with Core Graphics, as the config says. SwiftTerm binds its
    /// Metal surface to the window the view is in, so the switch waits until there is
    /// one; a terminal is made before it is on screen. When the view moves to another
    /// window, SwiftTerm binds the surface again by itself.
    private func applyRenderer() {
        guard let config, window != nil, config.usesMetalRenderer != isUsingMetalRenderer else {
            return
        }

        do {
            try setUseMetal(config.usesMetalRenderer)
        } catch {
            Self.logger.error("Could not switch the Metal renderer: \(String(describing: error), privacy: .public)")
        }
    }

    /// Sets every color, even one the config leaves out, so nothing is left over from the
    /// previous theme after a light/dark switch. The system colors take the value they
    /// have in the view's appearance.
    private func applyColors(_ config: Config) {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            installColors(config.palette)
            nativeBackgroundColor = config.background
            nativeForegroundColor = config.foreground
            caretColor = config.cursorColor ?? config.foreground
            caretTextColor = config.cursorText ?? config.background
            selectedTextBackgroundColor = config.selectionBackground ?? .selectedTextBackgroundColor
            selectedTextForegroundColor = config.selectionForeground ?? config.foreground
        }
    }
}
