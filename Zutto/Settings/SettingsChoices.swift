//
//  SettingsChoices.swift
//  Zutto
//

import Foundation

/// The names the settings window offers for a theme, a font and a sound, as they were
/// when it came to the front last.
nonisolated struct SettingsChoices: Equatable, Sendable {
    var themes: [String] = []
    var fonts: [String] = []
    var sounds: [String] = []

    /// The names that have the text in them, in any letter case. All of them for none.
    static func names(_ names: [String], with text: String) -> [String] {
        let text = text.trimmingCharacters(in: .whitespaces)

        return text.isEmpty ? names : names.filter { $0.localizedStandardContains(text) }
    }
}
