//
//  GhosttyImportError.swift
//  Hangar
//

import Foundation

/// What can go wrong when Ghostty's settings are copied.
nonisolated enum GhosttyImportError: Error, Equatable {
    /// Hangar has a config of its own by now. It is never replaced.
    case hangarConfigExists

    /// There is no Ghostty config with a setting in it.
    case nothingToCopy

    /// Hangar's config or a theme could not be written.
    case unwritable(reason: String)

    /// The failure in words, for the person and the log.
    var message: String {
        switch self {
        case .hangarConfigExists: String(localized: "Hangar already has a config of its own, which was left as it is.")
        case .nothingToCopy: String(localized: "No Ghostty settings were found.")
        case .unwritable(let reason): String(localized: "The settings could not be written: \(reason)")
        }
    }
}
