//
//  Color+NSColor.swift
//  Hangar
//

import AppKit
import SwiftTerm

nonisolated extension Color {
    /// The terminal color SwiftTerm's view makes of an AppKit color it is given, so that
    /// the headless terminal reports the same numbers as the window's: the color in
    /// sRGB, each part cut down to 16 bits (SwiftTerm's `getTerminalColor()`,
    /// `MacExtensions.swift` 16–28 at `6d86d9f`, which is not public).
    ///
    /// A system color takes the value it has in the current drawing appearance.
    convenience init(_ color: NSColor) {
        guard let color = color.usingColorSpace(.sRGB) else {
            let fallback = Color.defaultForeground

            self.init(red: fallback.red, green: fallback.green, blue: fallback.blue)

            return
        }

        self.init(
            red: Self.part(color.redComponent),
            green: Self.part(color.greenComponent),
            blue: Self.part(color.blueComponent)
        )
    }

    /// A part of a color between 0 and 1 as 16 bits. Extended sRGB can lie outside.
    private static func part(_ value: CGFloat) -> UInt16 {
        UInt16(min(max(value, 0), 1) * 65535)
    }
}
