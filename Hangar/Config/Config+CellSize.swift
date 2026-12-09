//
//  Config+CellSize.swift
//  Hangar
//

import AppKit

// How large one of the terminal's cells is with the configured font, as SwiftTerm
// measures it (`computeFontDimensions` in `AppleTerminalView.swift`): the width of "W"
// and the font's line height, each snapped to the screen's pixels.

nonisolated extension Config {
    /// The size of a terminal cell in points, on a screen with this many pixels to a point.
    @MainActor
    func cellSize(backingScale scale: CGFloat) -> CGSize {
        let font = font
        let lineHeight = ceil(CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font))

        return CGSize(
            width: max(1, (Self.widthOfW(in: font) * scale).rounded() / scale),
            height: max(1, ceil(lineHeight * scale) / scale)
        )
    }

    /// How far "W" advances, looked up by its character, as SwiftTerm does.
    @MainActor
    private static func widthOfW(in font: NSFont) -> CGFloat {
        var characters: [UniChar] = [0x57]
        var glyphs: [CGGlyph] = [0]

        guard CTFontGetGlyphsForCharacters(font, &characters, &glyphs, 1) else {
            return font.advancement(forGlyph: font.glyph(withName: "W")).width
        }

        return font.advancement(forGlyph: NSGlyph(glyphs[0])).width
    }
}
