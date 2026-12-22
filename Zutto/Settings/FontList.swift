//
//  FontList.swift
//  Zutto
//

/// The fonts of the config in the order they are tried, and what the person does to
/// them.
nonisolated struct FontList: Equatable, Sendable {
    let fonts: [String]

    /// The fonts the Mac has, or none before they were listed.
    let installed: [String]

    /// The list with a font at its end, once.
    func adding(_ font: String) -> [String] {
        fonts.contains(font) ? fonts : fonts + [font]
    }

    func removing(_ font: String) -> [String] {
        fonts.filter { $0 != font }
    }

    /// The list with a font one place up (-1) or down (1), or `nil` where there is none.
    func moving(_ font: String?, by step: Int) -> [String]? {
        guard let index = fonts.firstIndex(where: { $0 == font }), fonts.indices.contains(index + step) else {
            return nil
        }

        var moved = fonts

        moved.swapAt(index, index + step)

        return moved
    }

    /// Whether the Mac does not have the font. The system finds one in any letter case.
    func isMissing(_ font: String) -> Bool {
        !installed.isEmpty && !SettingsChoices.has(font, among: installed)
    }
}
