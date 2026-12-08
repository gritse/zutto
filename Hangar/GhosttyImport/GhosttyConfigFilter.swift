//
//  GhosttyConfigFilter.swift
//  Hangar
//

import Foundation

/// Makes the lines of Ghostty's config files into lines of Hangar's config: each line
/// is read as Hangar reads its own (`ConfigLine`), and only a setting Hangar has, with
/// a value it can use (`ConfigSetting`), is kept, written out anew as `key = value`.
/// Comments and blank lines go. A setting given more than once keeps every line, in
/// order: the last one wins for a setting given once, as in Ghostty, and every one
/// counts for one that repeats.
nonisolated enum GhosttyConfigFilter {
    /// The lines for Hangar's config, and what was left out.
    static func filter(_ ghosttyLines: [String]) -> (lines: [String], summary: GhosttyImportSummary) {
        var lines: [String] = []
        var summary = GhosttyImportSummary()

        for text in ghosttyLines {
            let trimmed = text.trimmingCharacters(in: .whitespaces)

            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else {
                continue
            }

            guard let line = ConfigLine(trimmed) else {
                appendOnce(trimmed, to: &summary.unreadableLines)

                continue
            }

            guard let setting = ConfigSetting.named(line.key) else {
                appendOnce(line.key, to: &summary.unknownKeys)

                continue
            }

            guard setting.accepts(line.value) else {
                appendOnce("\(line.key) = \(line.value)", to: &summary.unusableValues)

                continue
            }

            lines.append(written(line))
        }

        summary.copied = lines.count

        return (lines, summary)
    }

    /// The line as Hangar's config writes it. A value with spaces at either end, or with
    /// double quotes around it, is written in double quotes, so that it reads back as it
    /// is, and an empty one, which puts the setting back to its default, as nothing.
    private static func written(_ line: ConfigLine) -> String {
        let value = line.value

        guard !value.isEmpty else {
            return "\(line.key) ="
        }

        let needsQuotes = value.trimmingCharacters(in: .whitespaces) != value || value.withoutSurroundingQuotes != value

        return needsQuotes ? "\(line.key) = \"\(value)\"" : "\(line.key) = \(value)"
    }

    /// Adds the text at the end of the list, unless it is there already.
    private static func appendOnce(_ text: String, to list: inout [String]) {
        if !list.contains(text) {
            list.append(text)
        }
    }
}
