//
//  ConfigColor+NSColor.swift
//  Zutto
//

import AppKit

nonisolated extension ConfigColor {
    /// The colour the config writes so. What is none is black.
    static func color(_ text: String) -> NSColor {
        Config.parseColor(text).map(Config.nsColor) ?? .black
    }

    /// How the config writes a colour: `#rrggbb`, in sRGB, to which one outside of it is
    /// brought.
    static func hex(_ color: NSColor) -> String {
        guard let color = color.usingColorSpace(.sRGB) else {
            return "#000000"
        }

        let components = [color.redComponent, color.greenComponent, color.blueComponent].map { component in
            let value = String(Int((component.clamped(to: 0...1) * 255).rounded()), radix: 16)

            return value.count == 1 ? "0" + value : value
        }

        return "#" + components.joined()
    }
}
