//
//  NSAppearance+Dark.swift
//  Zutto
//

import AppKit

extension NSAppearance {
    /// The dark or the light appearance.
    static func named(isDark: Bool) -> NSAppearance? {
        NSAppearance(named: isDark ? .darkAqua : .aqua)
    }

    /// Whether it is a dark one, whatever its contrast.
    var isDark: Bool {
        bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }
}
