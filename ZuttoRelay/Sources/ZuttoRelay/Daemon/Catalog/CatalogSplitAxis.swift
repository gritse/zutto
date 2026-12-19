//
//  CatalogSplitAxis.swift
//  Zutto
//

/// Which way a split of a tab is divided, with Ghostty's words: `horizontal` has
/// its first part on the left and its second on the right, `vertical` its first
/// above and its second below. A word that is not known cannot be read: another
/// way of dividing would come with a new version of the protocol.
public nonisolated enum CatalogSplitAxis: String, Codable, Sendable {
    /// Side by side: the first on the left, the second on the right.
    case horizontal

    /// One above the other: the first above, the second below.
    case vertical
}
