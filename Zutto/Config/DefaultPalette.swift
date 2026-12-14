//
//  DefaultPalette.swift
//  Zutto
//

import SwiftTerm

/// The 16 ANSI colours a config has where neither a theme nor a `palette` line gives
/// one: a set for a light background and one for a dark, so that each colour stays
/// readable on the background it is drawn on. They are GitHub's Primer terminal
/// colours, "GitHub Light Default" and "GitHub Dark Default" among the themes that come
/// with Zutto, made as a pair to be read, but for the light set's yellow: Primer's
/// `#4D2D00` is a dark brown, under which black text (`30;43`, the world-writable
/// folders of `ls -G`) had a contrast of 1.18:1, so it is Primer's own attention
/// yellow, `#9A6700`, with 3:1 for black on it and 4.9:1 on white. Every colour but the
/// dark set's black stands out from Zutto's default background (white, or the system's
/// dark text background) by a WCAG contrast of 3:1 or more. SwiftTerm's own colours,
/// Terminal.app's, are for a light background: their blues are near-invisible on a
/// dark one. The 240 others follow from these 16, as SwiftTerm derives them
/// (`base16Lab`).
///
/// They are made for text on the default background. As the backgrounds of cells some
/// pairs read poorly, as in Ghostty's own default colours: on light, black on green
/// (2:1) and white on blue (1.1:1); on dark, white on blue or on red (1.3:1).
nonisolated enum DefaultPalette {
    /// The colours on a light background.
    static let light: [Color] = colors([
        0x24292F, 0xCF222E, 0x116329, 0x9A6700, 0x0969DA, 0x8250DF, 0x1B7C83, 0x6E7781,
        0x57606A, 0xA40E26, 0x1A7F37, 0x633C01, 0x218BFF, 0xA475F9, 0x3192AA, 0x8C959F,
    ])

    /// The colours on a dark background.
    static let dark: [Color] = colors([
        0x484F58, 0xFF7B72, 0x3FB950, 0xD29922, 0x58A6FF, 0xBC8CFF, 0x39C5CF, 0xB1BAC4,
        0x6E7681, 0xFFA198, 0x56D364, 0xE3B341, 0x79C0FF, 0xD2A8FF, 0x56D4DD, 0xFFFFFF,
    ])

    /// The set for a background that is light or dark.
    static func colors(onLightBackground isLight: Bool) -> [Color] {
        isLight ? light : dark
    }

    private static func colors(_ values: [UInt32]) -> [Color] {
        values.map { value in
            // SwiftTerm's components are 16 bits: 0xAB is 0xABAB.
            func component(_ shift: UInt32) -> UInt16 {
                UInt16((value >> shift) & 0xFF) * 0x101
            }

            return Color(red: component(16), green: component(8), blue: component(0))
        }
    }
}
