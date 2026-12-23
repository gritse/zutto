//
//  CatalogSplitNode.swift
//  Zutto
//

/// The layout of a split tab, as a small binary tree: a leaf is a pane, which is a
/// session of the catalog named by its id, and every other node divides its room
/// between two nodes, the first taking `ratio` of it.
///
/// ```
/// {"session":"8F3A…"}
/// {"axis":"horizontal","first":{"session":"8F3A…"},"ratio":0.5,"second":{"session":"9A1B…"}}
/// ```
///
/// A node with `session` is a pane, any other a split; a field that is not known is
/// skipped. How deep a layout a peer sends can be is bounded by the line it comes in
/// (`DaemonLine.deepest`), how many panes it has by the catalog
/// (`CatalogLimits.splitPanes`).
public nonisolated indirect enum CatalogSplitNode: Codable, Equatable, Sendable {
    /// A pane: the session it shows.
    case pane(session: String)

    /// Two nodes side by side or one above the other, the first taking `ratio` of
    /// the room.
    case split(axis: CatalogSplitAxis, ratio: Double, first: CatalogSplitNode, second: CatalogSplitNode)

    /// The least and the most of its room the first node of a split takes.
    public static let ratios = 0.1...0.9

    /// The sessions of its panes, in the layout's order: the first node's before
    /// the second's.
    public var sessions: [String] {
        switch self {
        case .pane(let session):
            [session]

        case .split(_, _, let first, let second):
            first.sessions + second.sessions
        }
    }

    /// The same layout with every ratio within `ratios`, rounded to three decimals,
    /// as the catalog keeps it.
    public var kept: CatalogSplitNode {
        switch self {
        case .pane:
            self

        case .split(let axis, let ratio, let first, let second):
            .split(axis: axis, ratio: Self.keptRatio(ratio), first: first.kept, second: second.kept)
        }
    }

    /// The layout with only the panes whose sessions `keeps` says, or `nil` when
    /// none is left: a split that lost one of its two nodes is replaced by the
    /// other, as Ghostty takes a pane out of its tree.
    public func keeping(_ keeps: (String) -> Bool) -> CatalogSplitNode? {
        switch self {
        case .pane(let session):
            return keeps(session) ? self : nil

        case .split(let axis, let ratio, let first, let second):
            let first = first.keeping(keeps)
            let second = second.keeping(keeps)

            guard let first, let second else {
                return first ?? second
            }

            return .split(axis: axis, ratio: ratio, first: first, second: second)
        }
    }

    /// A ratio as the catalog keeps it; one that is no number, which no JSON
    /// carries, is half.
    public static func keptRatio(_ ratio: Double) -> Double {
        guard ratio.isFinite else {
            return 0.5
        }

        let clamped = min(max(ratio, ratios.lowerBound), ratios.upperBound)

        return (clamped * 1000).rounded() / 1000
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        if let session = try container.decodeIfPresent(String.self, forKey: .session) {
            self = .pane(session: session)

            return
        }

        self = .split(
            axis: try container.decode(CatalogSplitAxis.self, forKey: .axis),
            ratio: try container.decode(Double.self, forKey: .ratio),
            first: try container.decode(CatalogSplitNode.self, forKey: .first),
            second: try container.decode(CatalogSplitNode.self, forKey: .second)
        )
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        switch self {
        case .pane(let session):
            try container.encode(session, forKey: .session)

        case .split(let axis, let ratio, let first, let second):
            try container.encode(axis, forKey: .axis)
            try container.encode(ratio, forKey: .ratio)
            try container.encode(first, forKey: .first)
            try container.encode(second, forKey: .second)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case session
        case axis
        case ratio
        case first
        case second
    }
}
