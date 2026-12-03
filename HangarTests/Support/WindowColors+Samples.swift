//
//  WindowColors+Samples.swift
//  HangarTests
//

import SwiftTerm
@testable import Hangar

extension WindowColor {
    /// A color from the 8-bit parts a config or a theme names it with, widened as
    /// SwiftTerm widens them.
    init(red8: UInt16, green8: UInt16, blue8: UInt16) {
        self.init(Color(red8: red8, green8: green8, blue8: blue8))
    }
}

extension WindowColors {
    /// The colors of a window with a dark blue theme: a foreground of `#a0b0c0`, a
    /// background of `#102030`, and SwiftTerm's 16 colors with `#cc0000` as the red.
    static var sample: WindowColors {
        var palette = Color.defaultInstalledColors.map { WindowColor($0) }

        palette[1] = WindowColor(red8: 0xCC, green8: 0, blue8: 0)

        return WindowColors(
            foreground: WindowColor(red8: 0xA0, green8: 0xB0, blue8: 0xC0),
            background: WindowColor(red8: 0x10, green8: 0x20, blue8: 0x30),
            palette: palette
        )
    }
}
