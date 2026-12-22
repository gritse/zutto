//
//  WorkspacesStore+SettingsLooks.swift
//  Zutto
//

import SwiftUI

// What the settings window binds to of the theme, the fonts, the colours and the sounds.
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

    var settingsFonts: [String] {
        get {
            settingsForm.fonts
        }
        set {
            send(.settings(.changed(settingsForm.edits(listing: newValue))))
        }
    }

    /// The colour of a setting, as its well shows it.
    subscript(settingColor key: String) -> Color {
        get {
            Color(nsColor: ConfigColor.color(settingsForm.colorHex(key, isDark: isDark)))
        }
        set {
            send(.settings(.adjusted(settingsForm.edits(coloring: key, with: NSColor(newValue), isDark: state.isDark))))
        }
    }

    /// One of the 16 ANSI colours.
    subscript(settingPaletteColor index: Int) -> Color {
        get {
            Color(nsColor: ConfigColor.color(settingsForm.paletteHex(index, isDark: isDark)))
        }
        set {
            send(.settings(.adjusted(settingsForm.edits(coloringPaletteEntry: index, with: NSColor(newValue), isDark: state.isDark))))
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
            send(.settings(.changed(settingsForm.edits(sounding: newValue, for: attention))))

            if let sound = state.config.attentionSound(for: attention ?? .needsInput) {
                send(.settings(.soundChosen(sound)))
            }
        }
    }

    private var isDark: Bool {
        observed(\.isDark, as: \.isDark)
    }
}
