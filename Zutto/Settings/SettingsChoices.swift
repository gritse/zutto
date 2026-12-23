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

    /// Whether a name is among those there are. The system finds a font, a sound and a
    /// theme's file in any letter case.
    static func has(_ name: String, among names: [String]) -> Bool {
        names.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
    }

    /// The names that have the text in them, in any letter case. All of them for none.
    static func names(_ names: [String], with text: String) -> [String] {
        let text = text.trimmingCharacters(in: .whitespaces)

        return text.isEmpty ? names : names.filter { $0.localizedStandardContains(text) }
    }
}
