//
//  SettingsForm+Changes.swift
//  Zutto
//

// Whether a setting is another than it is without the config's lines: with the theme's
// value, or else the default. Only then is there something to take back, and a control that
// is set to that value takes the lines out, so that none stays that says nothing. With a
// theme for each appearance a colour's line always says something, as the other theme may
// have another colour there (`hasTwoThemes`).

nonisolated extension SettingsForm {
    /// Whether the config gives the settings of a row another value than they have without
    /// it, or one that cannot be read. A line that says the default already changes nothing.
    func isChanged(_ row: SettingsRow) -> Bool {
        guard isSet(row.keys) else {
            return false
        }

        return unreadable(row.keys) != nil || !shows(row, as: changed(by: row.keys.map(ConfigEdit.reset)))
    }

    /// Whether the config gives one of the 16 colours another value than it has without it.
    func isPaletteColorChanged(_ index: Int) -> Bool {
        let isSet = (config.own["palette"] ?? []).contains { ConfigValueKind.paletteEntry($0)?.index == index }

        return isSet && (hasTwoThemes || paletteLook(index) != changed(by: [.setPaletteColor(index: index, color: nil)]).paletteLook(index))
    }

    /// What a new value changes: the config's line, or none where the setting looks the
    /// same without one.
    ///
    /// - Parameters:
    ///   - edit: What gives the setting the value.
    ///   - reset: What takes its lines out.
    ///   - look: What the control shows of the setting.
    func edits<Look: Equatable>(_ edit: ConfigEdit, unless reset: ConfigEdit, shows look: (SettingsForm) -> Look) -> [ConfigEdit] {
        [look(changed(by: [edit])) == look(changed(by: [reset])) ? reset : edit]
    }

    /// The colour of a setting in the light and in the dark appearance: a system colour is
    /// another in each, and one the config gives is not.
    func look(_ key: String) -> [String] {
        [false, true].map { colorHex(key, isDark: $0) }
    }

    func paletteLook(_ index: Int) -> [String] {
        [false, true].map { paletteHex(index, isDark: $0) }
    }

    func changed(by edits: [ConfigEdit]) -> SettingsForm {
        SettingsForm(config: config, drafts: edits)
    }

    private func shows(_ row: SettingsRow, as other: SettingsForm) -> Bool {
        switch row.control {
        case .toggle(_, _, let off): isOn(row.id, off: off) == other.isOn(row.id, off: off)
        case .choice: choice(row.id) == other.choice(row.id)
        case .number: number(row.id) == other.number(row.id)
        case .share(let range): share(row.id, in: range) == other.share(row.id, in: range)
        case .theme: theme == other.theme
        case .color: !hasTwoThemes && look(row.id) == other.look(row.id)
        case .font: font == other.font
        case .palette: !hasTwoThemes && ConfigValueKind.paletteIndices.allSatisfy { paletteLook($0) == other.paletteLook($0) }
        case .sound(let attention): sound(for: attention) == other.sound(for: attention)
        case .windowSize: config.windowGrid == other.config.windowGrid
        case .scrollSpeeds: scrollMultiplier == other.scrollMultiplier
        case .programs: programs == other.programs
        case .editConfigFile: true
        }
    }
}
