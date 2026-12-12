//
//  ConfigCheck.swift
//  Zutto
//

import Foundation

/// Finds what a config file says that Zutto cannot use, line by line, with the tests
/// the loader applies: the lines above the settings reference (`ConfigReference`),
/// read as `ConfigLine` reads them, each key looked up in the table of settings and
/// its value tried with `ConfigSetting.accepts`. So the check and the loader cannot
/// disagree about a setting: what the check names, the loader ignores.
///
/// It is stricter in one way: it names every line with a value that cannot be read,
/// also one a later line of the same setting replaces, and a line with bytes that are
/// not UTF-8.
///
/// What it repeats of a line is cut short and has its control characters taken out
/// (`shown`): the check runs without asking under Claude Code's skill, and must neither
/// print a file out nor send a terminal escape sequences from one.
nonisolated enum ConfigCheck {
    /// The problems of a config's text, in the order of its lines.
    ///
    /// - Parameter isTheme: Says whether a theme of this name is there, in the
    ///   person's `themes` folder or among the themes that come with Zutto.
    static func problems(in text: String, isTheme: (String) -> Bool) -> [ConfigProblem] {
        var problems: [ConfigProblem] = []

        for (index, raw) in ConfigReference.linesAbove(in: text).enumerated() {
            let number = index + 1

            if let text = problem(of: raw, isTheme: isTheme) {
                problems.append(ConfigProblem(line: number, text: text))
            }
        }

        return problems
    }

    /// How many lines of the text set something: those above the reference that
    /// `ConfigLine` reads.
    static func settingCount(in text: String) -> Int {
        ConfigReference.linesAbove(in: text).count { ConfigLine($0) != nil }
    }

    /// What is wrong with one line, or `nil` for a line that is fine: a blank line, a
    /// comment, or a setting Zutto has with a value it takes.
    private static func problem(of raw: Substring, isTheme: (String) -> Bool) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)

        guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else {
            return nil
        }

        guard !ConfigText.hasUnreadableBytes(raw) else {
            return "not UTF-8 text"
        }

        guard let line = ConfigLine(raw), !line.key.isEmpty else {
            return "not key = value"
        }

        guard let setting = ConfigSetting.named(line.key) else {
            return "\(shown(line.key)): no such setting"
        }

        guard setting.accepts(line.value) else {
            return "\(line.key) = \(shown(line.value)): takes \(setting.kind.allowed)"
        }

        if setting.key == "theme", !line.value.isEmpty {
            let missing = ThemeSetting(value: line.value).names.filter { !isTheme($0) }

            if !missing.isEmpty {
                return "\(line.key) = \(shown(line.value)): no such theme: " + shown(missing.joined(separator: ", "))
            }
        }

        return nil
    }

    /// How long a part of a line the check repeats is at most.
    static let shownLength = 60

    /// The text without control characters, cut to `shownLength` characters with `…`.
    static func shown(_ text: String) -> String {
        let clean = String(String.UnicodeScalarView(text.unicodeScalars.filter { $0.properties.generalCategory != .control }))

        return clean.count > shownLength ? String(clean.prefix(shownLength)) + "…" : clean
    }
}
