//
//  GhosttyConfigImporting.swift
//  Zutto
//

/// Copies the person's Ghostty settings into Zutto's own, once, wherever both are kept.
protocol GhosttyConfigImporting {
    /// Whether there is anything to offer: Zutto has no config that sets something,
    /// Ghostty has one with at least one setting Zutto has, and the question was not
    /// asked before.
    var isAvailable: Bool { get }

    /// Remembers that the question was asked. From then on nothing is available.
    func rememberOffer()

    /// Copies the settings of Ghostty's config that Zutto has into Zutto's, and the
    /// theme it names from Ghostty's own themes folder into Zutto's. After that the two
    /// are separate. A config Zutto already has is never replaced, but one that sets
    /// nothing, as the one Zutto writes by itself.
    ///
    /// - Returns: What was copied, and what was left out and why.
    @discardableResult
    func copy() throws(GhosttyImportError) -> GhosttyImportSummary
}
