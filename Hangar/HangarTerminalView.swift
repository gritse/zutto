//
//  HangarTerminalView.swift
//  Hangar
//

import AppKit
import SwiftTerm

/// The terminal view: takes keyboard focus as soon as it lands in a window and
/// restyles itself whenever its config changes.
final class HangarTerminalView: LocalProcessTerminalView {
    var config: Config? {
        didSet {
            guard let config, config != oldValue else {
                return
            }

            apply(config)
        }
    }

    /// Makes `macos-option-as-alt` work per Option key. Call once at launch.
    ///
    /// SwiftTerm has one switch for both Option keys and its key handling cannot be
    /// overridden, so the switch is set as each key press arrives.
    static func installOptionKeyMonitor() {
        _ = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if let terminal = event.window?.firstResponder as? HangarTerminalView, let config = terminal.config {
                let optionKeysDown = event.modifierFlags.rawValue & config.optionAsAltKeys

                terminal.optionAsMetaKey = optionKeysDown != 0
            }

            return event
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        window?.makeFirstResponder(self)
        updateWindowBackground()
    }

    private func apply(_ config: Config) {
        font = config.font
        fontSmoothing = config.fontThicken

        // Every color is set even when the config leaves it out, so nothing is
        // left over from the previous theme after a light/dark switch.
        installColors(config.palette)
        nativeBackgroundColor = config.background
        nativeForegroundColor = config.foreground

        if config.backgroundOpacity < 1 {
            backgroundOpacity = config.backgroundOpacity
        }

        caretColor = config.cursorColor ?? config.foreground
        caretTextColor = config.cursorText ?? config.background
        selectedTextBackgroundColor = config.selectionBackground ?? .selectedTextBackgroundColor
        selectedTextForegroundColor = config.selectionForeground ?? config.foreground

        updateWindowBackground()
    }

    /// A translucent terminal only shows through a window that is itself see-through.
    private func updateWindowBackground() {
        guard let window, let config else {
            return
        }

        let translucent = config.backgroundOpacity < 1

        window.isOpaque = !translucent
        window.backgroundColor = translucent ? .clear : .windowBackgroundColor
    }
}
