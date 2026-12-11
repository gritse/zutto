//
//  TerminalView+Style.swift
//  Zutto
//

import AppKit
import os
import SwiftTerm
import ZuttoRelay

// How a terminal view is styled from the settings. Both terminal views of a tab are
// styled the same way.

extension TerminalView {
    private static let styleLogger = Logger(subsystem: "com.secfolder.Zutto", category: "Terminal")

    /// Styles the view with everything the settings say about a terminal.
    func style(with config: Config) {
        font = config.font
        fontSmoothing = config.fontThicken

        // Scrolling and the pointer work as in Ghostty. On a Retina display Ghostty's
        // trackpad distance equals SwiftTerm's at the same multiplier: Ghostty doubles the
        // trackpad's points but divides them by a cell height in pixels.
        scrollSensitivity = config.scrollMultiplier.precision
        discreteScrollMultiplier = config.scrollMultiplier.discrete
        limitsWheelReports = false

        applyColors(of: config)
        applyRenderer(of: config)
    }

    /// Draws with Metal or with Core Graphics, as the config says. SwiftTerm binds its
    /// Metal surface to the window the view is in, so the switch waits until there is
    /// one; a terminal is made before it is on screen. So a view calls this again when
    /// it lands in a window. When the view moves to another window, SwiftTerm binds the
    /// surface again by itself.
    func applyRenderer(of config: Config) {
        guard window != nil, config.usesMetalRenderer != isUsingMetalRenderer else {
            return
        }

        do {
            try setUseMetal(config.usesMetalRenderer)
        } catch {
            Self.styleLogger.error("Could not switch the Metal renderer: \(String(describing: error), privacy: .public)")
        }
    }

    /// Sets every color, even one the config leaves out, so nothing is left over from the
    /// previous theme after a light/dark switch. The system colors take the value they
    /// have in the view's appearance.
    ///
    /// The terminal answers with them too: the cursor's color, when the config has one,
    /// to `OSC 12 ; ?` (else the foreground color), and light or dark, as the background
    /// is (`WindowColor.isLight`), to `CSI ? 996 n`, whichever theme or appearance made
    /// it so. A program that asked to be told of a change is not told here: the view
    /// does that once whoever else answers it knows the colors too
    /// (`announceColorScheme(changedFrom:)`).
    func applyColors(of config: Config) {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            installColors(config.palette)
            nativeBackgroundColor = config.background
            nativeForegroundColor = config.foreground
            caretColor = config.cursorColor ?? config.foreground
            caretTextColor = config.cursorText ?? config.background
            selectedTextBackgroundColor = config.selectionBackground ?? .selectedTextBackgroundColor
            selectedTextForegroundColor = config.selectionForeground ?? config.foreground

            setDefaultCursorColor(config.cursorColor.map { Color($0) })

            let isLight = WindowColor(Color(config.background)).isLight

            updateColorScheme(isLight ? .light : .dark, notify: false)
        }
    }

    /// Tells a program that asked to be told (`CSI ? 2031 h`) that the terminal turned
    /// light or dark, when it did since it was `before`.
    func announceColorScheme(changedFrom before: TerminalColorScheme) {
        if colorScheme != before {
            notifyColorScheme()
        }
    }
}
