//
//  GhosttyImportSummary+Samples.swift
//  Zutto
//

nonisolated extension GhosttyImportSummary {
    /// A copy that left out something of each kind, for previews and tests.
    static let sample = GhosttyImportSummary(
        copied: 7,
        unknownKeys: ["shell-integration-features", "cursor-style"],
        unusableValues: ["font-size = big"],
        unreadableLines: ["fontsize"]
    )
}
