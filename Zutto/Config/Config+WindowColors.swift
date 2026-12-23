//
//  Config+WindowColors.swift
//  Zutto
//

import AppKit
import SwiftTerm
import ZuttoRelay

// The colors a terminal styled with the settings answers with, as the session side is
// told them (`WindowColors`): by a tab's view, and by the window to its agent for the
// tabs no view shows (`CatalogSettings.colors`). One way to make them, so that the two
// are the same colors.

nonisolated extension Config {
    /// The colors in the drawing appearance that is current, which decides what a
    /// system color is: read inside `performAsCurrentDrawingAppearance`.
    var currentWindowColors: WindowColors {
        WindowColors(
            foreground: WindowColor(Color(foreground)),
            background: WindowColor(Color(background)),
            palette: palette.map { WindowColor($0) },
            cursor: cursorColor.map { WindowColor(Color($0)) }
        )
    }

    /// The colors in an appearance, as a view in it is styled with them.
    @MainActor
    func windowColors(in appearance: NSAppearance) -> WindowColors {
        var colors: WindowColors?

        appearance.performAsCurrentDrawingAppearance {
            colors = currentWindowColors
        }

        return colors ?? currentWindowColors
    }

    /// The colors in the appearance a terminal is drawn in now: what the window tells its
    /// agents for the tabs no view shows.
    @MainActor
    var windowColorsInEffect: WindowColors {
        windowColors(in: drawingAppearance)
    }

    /// The appearance of Zutto's window with these settings, which decides what the system
    /// colors in it are: the one that goes with the background, or else the Mac's, as the
    /// app shows it. The window gets it only once the settings are applied, so it is not
    /// asked for it.
    @MainActor
    var drawingAppearance: NSAppearance {
        isBackgroundDark.flatMap(NSAppearance.named(isDark:)) ?? NSApplication.shared.effectiveAppearance
    }
}
