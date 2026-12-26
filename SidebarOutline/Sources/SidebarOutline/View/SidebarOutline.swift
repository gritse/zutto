//
//  SidebarOutline.swift
//  SidebarOutline
//

import SwiftUI
import UniformTypeIdentifiers

/// A sidebar's list of rows, some of them under others, whose rows are SwiftUI views and
/// can be dragged into any order. It is AppKit's `NSOutlineView`, which draws the
/// selection, the drop line and the highlight, scrolls and opens a folder a drag rests
/// on, as it does in SwiftUI's own `List`.
///
/// It shows the nodes it is handed. What the person does comes back through closures, and
/// shows once the next nodes have it.
///
/// It never takes the keyboard: a click in it leaves that with whatever has it.
public struct SidebarOutline<Item: Identifiable, Row: View>: View where Item.ID: Sendable {
    public typealias ID = Item.ID

    let nodes: [OutlineNode<Item>]
    @Binding var selection: ID?
    let label: String
    let row: (Item) -> Row
    var actions = OutlineActions<ID>()
    var rowActions: OutlineRowActions<Item>?

    @State private var popoverPlace = OutlinePopoverPlace<ID>()

    /// - Parameters:
    ///   - selection: The selected item. It is written when the person selects a row, and
    ///     never with `nil`: a click beside the rows leaves the selection.
    ///   - label: What VoiceOver calls the outline.
    ///   - row: The row of an item. It keeps its state for as long as its item is among
    ///     the nodes, wherever it moves. It is in a view of AppKit's of its own, so it has
    ///     nothing of the environment around the outline: it is handed what it needs.
    public init(
        _ nodes: [OutlineNode<Item>],
        selection: Binding<ID?>,
        label: String,
        @ViewBuilder row: @escaping (Item) -> Row
    ) {
        self.nodes = nodes
        _selection = selection
        self.label = label
        self.row = row
    }

    public var body: some View {
        OutlineRepresentable(
            nodes: nodes,
            selection: $selection,
            label: label,
            actions: actions,
            rowActions: rowActions,
            popoverPlace: popoverPlace,
            row: row
        )
        .overlay(alignment: .topLeading) {
            if let popover = actions.popover {
                popover.anchor(popoverPlace)
            }
        }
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
    ///   - type: What the drag is on the pasteboard, a type of the app's own and another
    ///     than that of `onDrop`. The items themselves are not on it: the drag never
    ///     leaves this outline.
    ///   - rule: Says where a drag lands, for the place under the pointer, or `nil` where
    ///     it cannot. The outline draws its line or its highlight at the answer. It is
    ///     asked again with its own answer when the items are dropped, and has to give
    ///     the same one then. While the drag goes on it is handed the tree as it was when
    ///     the drag began, so an item in it may be gone from the app by then.
    ///   - perform: Called with the dropped items and their place.
    public func onMove(
        type: NSPasteboard.PasteboardType,
        rule: @escaping (OutlineDrop<ID>, OutlineTree<ID>) -> OutlinePlace<ID>?,
        perform: @escaping ([ID], OutlinePlace<ID>) -> Void
    ) -> Self {
        with { $0.move = OutlineMove(type: type, rule: rule, perform: perform) }
    }

    /// Takes what is dragged from elsewhere in the app, onto a row and anywhere on it, which
    /// AppKit highlights. A folder that such a drag rests on expands, whether it takes it
    /// or not. A row dragged from an outline never comes here.
    ///
    /// - Parameters:
    ///   - type: What the drag is on the pasteboard, in upper or lower case.
    ///   - isTaken: Whether an item takes it.
    ///   - perform: Called with the data of what was dropped, and the item.
    public func onDrop(
        of type: UTType,
        isTaken: @escaping (ID) -> Bool,
        perform: @escaping ([Data], ID) -> Void
    ) -> Self {
        with { $0.incoming = OutlineIncoming(type: type, isTaken: isTaken, perform: perform) }
    }

    /// Gives the rows a menu, with AppKit's ring around the row it is of. A `.contextMenu` in
    /// a row opens without the ring, and VoiceOver does not find it from the row.
    ///
    /// - Parameters:
    ///   - isOffered: Whether an item has a menu, or for `nil` the empty space.
    ///   - menu: The menu of an item, or for `nil` of the empty space, made as it opens.
    public func rowMenu(
        isOffered: @escaping (ID?) -> Bool = { _ in true },
        @ViewBuilder _ menu: @escaping (ID?) -> some View
    ) -> Self {
        with { $0.menu = OutlineMenu(isOffered: isOffered, content: { AnyView(menu($0)) }) }
    }

    /// Says whether a bar is right below the outline. It draws a line above one while there
    /// are more rows further down, as SwiftUI's list does.
    public func barBelow(_ isThere: Bool) -> Self {
        with { $0.hasBarBelow = isThere }
    }

    /// Gives rows buttons, which show at a row's trailing edge while the pointer is on it: in a
    /// header beside its arrow, in any other row in place of its badge (`outlineBadge`).
    ///
    /// - Parameters:
    ///   - isOffered: Whether an item has any now. The row of one that has none stays as it is
    ///     under the pointer, with its badge.
    ///   - actions: The buttons of an item.
    public func rowActions(
        isOffered: @escaping (Item) -> Bool = { _ in true },
        @ViewBuilder _ actions: @escaping (Item) -> some View
    ) -> Self {
        var changed = self

        changed.rowActions = OutlineRowActions(isOffered: isOffered, content: { AnyView(actions($0)) })

        return changed
    }

    /// Shows a popover beside a row, or beside the icon in it, while `popover` says which. It
    /// stays up, with what was typed in it, while the rows change and also when its own
    /// moves, which a `.popover` in the row does not.
    ///
    /// An outline has one, and a second `rowPopover` takes the place of the first: an app
    /// with several kinds says with `popover` which it is, and for which item, and makes
    /// the content for it.
    ///
    /// - Parameters:
    ///   - popover: The one that is up. It is written with `nil` once that closes, or when
    ///     its item has no row.
    ///   - spot: What it points at.
    public func rowPopover<Popover: Identifiable>(
        _ popover: Binding<Popover?>,
        beside spot: (Popover) -> OutlineSpot<ID>,
        @ViewBuilder content: @escaping (Popover) -> some View
    ) -> Self {
        let shown = popover.wrappedValue.map { (AnyHashable($0.id), spot($0)) }

        return with {
            $0.popover = OutlinePopover(shown: shown) { place in
                AnyView(OutlinePopoverAnchor(popover: popover, place: place, content: content))
            }
        }
    }

    private func with(_ change: (inout OutlineActions<ID>) -> Void) -> Self {
        var changed = self

        change(&changed.actions)

        return changed
    }
}

#Preview {
    struct Entry: Identifiable {
        let id: String
    }

    @Previewable @State var selection: String?

    return SidebarOutline([Entry(id: "One"), Entry(id: "Two")].map { OutlineNode($0) }, selection: $selection, label: "Preview") { entry in
        Label(entry.id, systemImage: "terminal")
    }
    .frame(width: 220, height: 200)
}
