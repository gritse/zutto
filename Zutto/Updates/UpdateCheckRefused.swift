//
//  UpdateCheckRefused.swift
//  Zutto
//

import Foundation

/// Why the updater may not look for a new version by itself: the config says
/// `auto-update = off`. Sparkle writes it to its log; the person is shown nothing.
nonisolated struct UpdateCheckRefused: LocalizedError {
    var errorDescription: String? {
        "auto-update = off: Zutto looks for a new version only when asked to."
    }
}
