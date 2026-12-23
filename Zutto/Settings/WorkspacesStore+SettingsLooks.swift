//
//  WorkspacesStore+SettingsLooks.swift
//  Zutto
//

import CoreGraphics

// What the settings window binds to of the theme, the font, the colours and the sounds.
// What goes on for a while, as dragging in the panel of colours or going through the
// themes with the arrow keys, is written once the person pauses.

extension WorkspacesStore {
    var settingsChoices: SettingsChoices {
        observed(\.settings.choices, as: \.settingsChoices)
    }

    var settingsTheme: ThemeChoice {
        get {
            settingsForm.theme
        }
        set {
            send(.settings(.adjusted(settingsForm.edits(choosing: newValue, isDark: state.isDark))))
        }
    }

    /// The theme's setting as the config has it, or `nil` for none.
    var settingsThemeSetting: String? {
        get {
            settingsForm.themeSetting
        }
        set {
            send(.settings(.adjusted(settingsForm.edits(puttingBackTheme: newValue))))
        }
    }

    var settingsFont: String? {
        get {
            settingsForm.font
        }
        set {
            send(.settings(.changed(settingsForm.edits(choosing: newValue))))
        }
    }

    /// The colour of a setting, as its well shows it.
    subscript(settingColor key: String) -> CGColor {
        get {
            ConfigColor.color(settingsForm.colorHex(key, isDark: isDark))
        }
        set {
            send(.settings(.adjusted(settingsForm.edits(coloring: key, with: newValue, isDark: state.isDark))))
        }
    }

    /// One of the 16 ANSI colours.
    subscript(settingPaletteColor index: Int) -> CGColor {
        get {
            ConfigColor.color(settingsForm.paletteHex(index, isDark: isDark))
        }
        set {
            send(.settings(.adjusted(settingsForm.edits(coloringPaletteEntry: index, with: newValue, isDark: state.isDark))))
        }
    }

    /// The word a sound setting has, or `nil` where the config gives none. What was chosen
    /// is played.
    ///
    /// - Parameter attention: The reason the sound is for, or `nil` for all of them.
    subscript(settingSound attention: Attention?) -> String? {
        get {
            settingsForm.sound(for: attention)
        }
        set {
            send(.settings(.soundChosen(
                settingsForm.edits(sounding: newValue, for: attention),
                heard: settingsForm.sound(chosen: newValue, for: attention)
            )))
        }
    }

    /// A share, as a slider goes through its values.
    subscript(settingShare key: String, in range: ClosedRange<Double>) -> Double {
        get {
            settingsForm.share(key, in: range)
        }
        set {
            send(.settings(.adjusted(settingsForm.edits(sharing: newValue, for: key, in: range))))
        }
    }

    private var isDark: Bool {
        observed(\.isDark, as: \.isDark)
    }
}
