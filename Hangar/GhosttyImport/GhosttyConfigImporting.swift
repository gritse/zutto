//
//  GhosttyConfigImporting.swift
//  Hangar
//

/// Copies the person's Ghostty settings into Hangar's own, once, wherever both are kept.
protocol GhosttyConfigImporting {
    /// Whether there is anything to offer: Hangar has no config of its own, Ghostty has
    /// one with at least one setting, and the question was not asked before.
    var isAvailable: Bool { get }

    /// Remembers that the question was asked. From then on nothing is available.
    func rememberOffer()

    /// Copies Ghostty's config into Hangar's, and the theme it names from Ghostty's own
    /// themes folder into Hangar's. After that the two are separate. A config Hangar
    /// already has is never replaced.
    func copy() throws(GhosttyImportError)
}
