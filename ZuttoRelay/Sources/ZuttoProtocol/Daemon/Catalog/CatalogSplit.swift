//
//  CatalogSplit.swift
//  Zutto
//

/// A tab of several panes, as the catalog has it: its id and its layout, whose
/// leaves are sessions of the catalog. Each pane is an ordinary session, with its
/// place among the sessions of its workspace; the split only says which sessions are
/// shown together, and how.
///
/// ```
/// {"id":"5C0D…","layout":{"axis":"horizontal","first":{"session":"8F3A…"},"ratio":0.5,"second":{"session":"9A1B…"}}}
/// ```
///
/// What is true of every split of a catalog, which applying a request and the
/// agent's own changes keep so (`Catalog+ApplyingSplits.swift`, `Catalog+Splits.swift`):
/// every leaf names a session the catalog has, and no session is a leaf twice, in
/// one split or in two; a split has 2 to `CatalogLimits.splitPanes` panes; all of
/// them are in one workspace; and every ratio is within `CatalogSplitNode.ratios`,
/// rounded to three decimals. That its sessions stand next to each other among
/// their workspace's is not: a Zutto shows a split where the earliest of them
/// stands.
public nonisolated struct CatalogSplit: Codable, Equatable, Sendable {
    /// A UUID as uppercase text, which the Zutto that made it chose.
    public var id: String

    /// Its panes and how they share the tab.
    public var layout: CatalogSplitNode

    public init(id: String, layout: CatalogSplitNode) {
        self.id = id
        self.layout = layout
    }

    /// The sessions of its panes, in the layout's order.
    public var sessions: [String] {
        layout.sessions
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case layout
    }
}
