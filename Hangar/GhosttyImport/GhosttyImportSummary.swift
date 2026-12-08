//
//  GhosttyImportSummary.swift
//  Hangar
//

import Foundation

/// What a copy of the person's Ghostty settings took over, and what it left out and why.
nonisolated struct GhosttyImportSummary: Equatable, Sendable {
    /// How many of what was left out of each kind the message names. The log names all.
    static let shownPerReason = 5

    /// How many lines went into Hangar's config.
    var copied = 0

    /// The keys Hangar has no setting for, each once, in the order they came.
    var unknownKeys: [String] = []

    /// The settings Hangar has whose value it cannot use, as `key = value`, each once.
    var unusableValues: [String] = []

    /// The lines that are neither a setting nor a comment, as they were written, each once.
    var unreadableLines: [String] = []

    /// How many files named with `config-file` were not read, as there were too many.
    var filesNotRead = 0

    /// The summary in words, for the person.
    var message: String {
        var parts = [String(localized: "Lines copied into Hangar's config: \(copied).")]

        if !unknownKeys.isEmpty {
            parts.append(String(localized: "Left out, as Hangar has no such setting: \(Self.listed(unknownKeys))."))
        }

        if !unusableValues.isEmpty {
            parts.append(String(localized: "Left out, as Hangar cannot use the value: \(Self.listed(unusableValues))."))
        }

        if !unreadableLines.isEmpty {
            parts.append(String(localized: "Left out, as they set nothing: \(Self.listed(unreadableLines))."))
        }

        if filesNotRead > 0 {
            parts.append(String(localized: "Config files not read, as Hangar reads \(GhosttyConfigFiles.maxFiles) at most: \(filesNotRead)."))
        }

        parts.append(String(localized: "Every setting Hangar has is listed at the end of the config, with what it takes."))

        return parts.joined(separator: "\n\n")
    }

    /// The first few items, and how many more there are.
    private static func listed(_ items: [String]) -> String {
        guard items.count > shownPerReason else {
            return items.formatted(.list(type: .and))
        }

        let more = String(localized: "\(items.count - shownPerReason) more")

        return (items.prefix(shownPerReason) + [more]).formatted(.list(type: .and))
    }
}
