//
//  WindowColor+Samples.swift
//  HangarTests
//

import SwiftTerm
@testable import HangarRelay

extension WindowColor {
    /// A color from the 8-bit parts a config or a theme names it with, widened as
    /// SwiftTerm widens them.
    init(red8: UInt16, green8: UInt16, blue8: UInt16) {
        self.init(Color(red8: red8, green8: green8, blue8: blue8))
    }
}
