//
//  GhosttyImportSummary.swift
//  Hangar
//

import Foundation

/// What a copy of the person's Ghostty settings took over, and what it left out and why.
nonisolated struct GhosttyImportSummary: Equatable, Sendable {
    /// How many lines went into Hangar's config.
    var copied = 0

    /// The keys Hangar has no setting for, each once, in the order they came.
    var unknownKeys: [String] = []

    /// The settings Hangar has whose value it cannot use, as `key = value`.
    var unusableValues: [String] = []

    /// The lines that are neither a setting nor a comment, as they were written.
    var unreadableLines: [String] = []

    /// The summary in words, for the person.
    var message: String {
        var parts = [String(localized: "Settings copied into Hangar's config: \(copied).")]

        if !unknownKeys.isEmpty {
            parts.append(String(localized: "Left out, as Hangar has no such setting: \(unknownKeys.formatted(.list(type: .and)))."))
        }

        if !unusableValues.isEmpty {
            parts.append(String(localized: "Left out, as Hangar cannot use the value: \(unusableValues.formatted(.list(type: .and)))."))
        }

        if !unreadableLines.isEmpty {
            parts.append(String(localized: "Left out, as they set nothing: \(unreadableLines.formatted(.list(type: .and)))."))
        }

        parts.append(String(localized: "Every setting Hangar has is listed at the end of the config, with what it takes."))

        return parts.joined(separator: "\n\n")
    }
}
