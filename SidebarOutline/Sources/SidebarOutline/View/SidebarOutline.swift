//
//  SidebarOutline.swift
//  SidebarOutline
//

import SwiftUI

/// A sidebar's list of rows, some of them under others, whose rows are SwiftUI views and
/// can be dragged into any order. It is AppKit's `NSOutlineView`, which draws the
/// selection, the drop line and the highlight, scrolls and opens a folder a drag rests
/// on, as it does in SwiftUI's own `List`.
///
/// It shows the nodes it is handed. What the person does comes back through closures, and
/// shows once the next nodes have it.
public struct SidebarOutline<Item: Identifiable, Row: View>: NSViewRepresentable where Item.ID: Sendable {
    public typealias ID = Item.ID

    let nodes: [OutlineNode<Item>]
    @Binding var selection: ID?
    let row: (Item) -> Row
    var actions = OutlineActions<ID>()

    /// - Parameters:
    ///   - selection: The selected item. It is written when the person selects a row, and
    ///     never with `nil`: a click beside the rows leaves the selection.
    ///   - row: The row of an item. It keeps its state for as long as its item is among
    ///     the nodes, wherever it moves.
    public init(_ nodes: [OutlineNode<Item>], selection: Binding<ID?>, @ViewBuilder row: @escaping (Item) -> Row) {
        self.nodes = nodes
        _selection = selection
        self.row = row
    }

    public func makeCoordinator() -> OutlineCoordinator<Item, Row> {
        OutlineCoordinator(row: row)
    }

    public func makeNSView(context: Context) -> NSScrollView {
        context.coordinator.scrollView
    }

    public func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coordinator = context.coordinator

        coordinator.row = row
        coordinator.actions = actions
        coordinator.rowSize = context.environment.sidebarRowSize
        coordinator.select = { selection = $0 }
        coordinator.show(nodes, selection: selection, isAnimated: !context.environment.accessibilityReduceMotion)
    }

    public static func dismantleNSView(_ scrollView: NSScrollView, coordinator: OutlineCoordinator<Item, Row>) {
        coordinator.close()
    }
}

extension SidebarOutline {
    /// Called when the person collapses or expands an item, or a drag that rests on one
    /// expands it.
    public func onExpansionChange(_ action: @escaping (ID, Bool) -> Void) -> Self {
        with { $0.expansionChanged = action }
    }

    /// Called when a row that can be selected is double-clicked.
    public func onDoubleClick(_ action: @escaping (ID) -> Void) -> Self {
        with { $0.doubleClicked = action }
    }

    /// Lets rows be dragged to another place.
    ///
    /// - Parameters:
    ///   - type: What the drag is on the pasteboard, a type of the app's own. The items
    ///     themselves are not on it: the drag never leaves this outline.
    ///   - rule: Says where a drag lands, for the place under the pointer, or `nil` where
    ///     it cannot. The outline draws its line or its highlight at the answer. It is
    ///     asked again with its own answer when the items are dropped, and has to give
    ///     the same one then.
    ///   - perform: Called with the dropped items and their place.
    public func onMove(
        type: NSPasteboard.PasteboardType,
        rule: @escaping (OutlineDrop<ID>, OutlineTree<ID>) -> OutlinePlace<ID>?,
        perform: @escaping ([ID], OutlinePlace<ID>) -> Void
    ) -> Self {
        with { $0.move = OutlineMove(type: type, rule: rule, perform: perform) }
    }

    /// Shows a popover beside a row, at its trailing edge, while `item` names it. It stays
    /// up, with what was typed in it, while the rows change and also when its own moves,
    /// which a `.popover` in the row does not.
    public func rowPopover(_ item: Binding<ID?>, @ViewBuilder content: @escaping (ID) -> some View) -> Self {
        with { $0.popover = OutlinePopover(item: item, content: { AnyView(content($0)) }) }
    }

    /// Leaves the keyboard with whatever has it when the outline is clicked.
    public func refusesKeyboard(_ refuses: Bool = true) -> Self {
        with { $0.refusesKeyboard = refuses }
    }

    private func with(_ change: (inout OutlineActions<ID>) -> Void) -> Self {
        var changed = self

        change(&changed.actions)

        return changed
    }
}
