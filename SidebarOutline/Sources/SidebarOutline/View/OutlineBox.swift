//
//  OutlineBox.swift
//  SidebarOutline
//

/// What stands for an item in the outline view, which tells its items apart by the object:
/// one box for an item, for as long as the item is shown.
final class OutlineBox<Item: Identifiable> {
    let id: Item.ID

    /// The item as it was shown last. Its children are not kept here: the coordinator's
    /// tree has them.
    var node: OutlineNode<Item>

    init(_ node: OutlineNode<Item>) {
        id = node.item.id
        self.node = node
    }
}
