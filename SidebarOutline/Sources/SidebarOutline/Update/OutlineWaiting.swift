//
//  OutlineWaiting.swift
//  SidebarOutline
//

/// What the outline was handed while a drag held its rows in place.
struct OutlineWaiting<Item: Identifiable> {
    let nodes: [OutlineNode<Item>]
    let selection: Item.ID?
    let isAnimated: Bool
}
