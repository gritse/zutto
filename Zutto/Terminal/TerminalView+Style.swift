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
    ///
    /// - Returns: The colors its terminal answers with now.
    @discardableResult
    func style(with config: Config) -> WindowColors? {
        font = config.font
        fontSmoothing = config.fontThicken

        // Scrolling and the pointer work as in Ghostty. On a Retina display Ghostty's
        // trackpad distance equals SwiftTerm's at the same multiplier: Ghostty doubles the
        // trackpad's points but divides them by a cell height in pixels.
        scrollSensitivity = config.scrollMultiplier.precision
        discreteScrollMultiplier = config.scrollMultiplier.discrete
        limitsWheelReports = false

        let colors = applyColors(of: config)

        applyRenderer(of: config)

        return colors
    }

    /// The appearance the view's colors are taken in: its own, and the app's for a view
    /// off screen that was given none, whose own keeps the one of the window it was in
    /// last, so that a tab not shown takes the appearance of now.
    var stylingAppearance: NSAppearance {
        window == nil && appearance == nil ? NSApplication.shared.effectiveAppearance : effectiveAppearance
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
    /// to `OSC 12 ; ?` (else the foreground color, which the cursor is then drawn in),
    /// and light or dark, as the background is (`WindowColor.isLight`), to
    /// `CSI ? 996 n`, whichever theme or appearance made it so. A cursor color a program
    /// set stays, drawn and answered, until the program gives it back. A program that
    /// asked to be told of other colors is not told here: the view does that once
    /// whoever else answers it knows them too (`announceColors(_:changedFrom:)`).
    ///
    /// - Returns: The colors the terminal answers with now, which AppKit's appearance
    ///   hands out of a closure, as an optional.
    @discardableResult
    func applyColors(of config: Config) -> WindowColors? {
        var colors: WindowColors?

        stylingAppearance.performAsCurrentDrawingAppearance {
            installColors(config.palette)
            nativeBackgroundColor = config.background
            nativeForegroundColor = config.foreground
            caretTextColor = config.cursorText ?? config.background
            selectedTextBackgroundColor = config.selectionBackground ?? .selectedTextBackgroundColor
            selectedTextForegroundColor = config.selectionForeground ?? config.foreground

            setDefaultCursorColor(config.cursorColor.map { Color($0) })

            let background = WindowColor(Color(config.background))

            updateColorScheme(background.isLight ? .light : .dark, notify: false)

            colors = config.currentWindowColors
        }

        return colors
    }

    /// Tells a program that asked to be told (`CSI ? 2031 h`) that the colors are other
    /// ones than `before`, so that it asks for them again: whenever one changed, not
    /// only light or dark, as two themes for the two appearances can both be dark.
    /// A view styled for the first time has no program to tell.
    func announceColors(_ colors: WindowColors?, changedFrom before: WindowColors?) {
        guard let before, colors != before else {
            return
        }

        notifyColorScheme()
    }
}
