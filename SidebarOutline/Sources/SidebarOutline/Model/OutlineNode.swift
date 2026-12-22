//
//  OutlineNode.swift
//  SidebarOutline
//

/// One item as the outline is to show it, with what is under it. The outline shows what
/// it is handed and nothing else: a folder that the person collapses says so
/// (`onExpansionChange`), and is collapsed once the next nodes say it is.
public nonisolated struct OutlineNode<Item: Identifiable> {
    /// What an item is drawn as.
    public enum Kind: Sendable {
        /// The header of a group, at the top level.
        case header

        case row
    }

    public var item: Item
    public var kind: Kind

    /// Whether it can have items under it: a folder can, also an empty one.
    public var isExpandable: Bool

    public var isExpanded: Bool
    public var isSelectable: Bool
    public var isDraggable: Bool

    /// Whether a click anywhere on the row collapses or expands it. For rows only: a click
    /// on a header does so by itself.
    public var togglesOnClick: Bool

    public var children: [OutlineNode]

    public init(
        _ item: Item,
        kind: Kind = .row,
        isExpandable: Bool = false,
        isExpanded: Bool = false,
        isSelectable: Bool = true,
        isDraggable: Bool = true,
        togglesOnClick: Bool = false,
        children: [OutlineNode] = []
    ) {
        self.item = item
        self.kind = kind
        self.isExpandable = isExpandable
        self.isExpanded = isExpanded
        self.isSelectable = isSelectable
        self.isDraggable = isDraggable
        self.togglesOnClick = togglesOnClick
        self.children = children
    }
}

extension OutlineNode: Sendable where Item: Sendable {}

extension OutlineNode: Equatable where Item: Equatable {}
