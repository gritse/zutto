//
//  OutlineRepresentable.swift
//  SidebarOutline
//

import SwiftUI

/// The outline view with its scroll view, in SwiftUI.
struct OutlineRepresentable<Item: Identifiable, Row: View>: NSViewRepresentable where Item.ID: Sendable {
    let nodes: [OutlineNode<Item>]
    @Binding var selection: Item.ID?
    let label: String
    let actions: OutlineActions<Item.ID>
    let headerActions: ((Item) -> AnyView)?
    let popoverPlace: OutlinePopoverPlace<Item.ID>
    let row: (Item) -> Row

    func makeCoordinator() -> OutlineCoordinator<Item, Row> {
        OutlineCoordinator(popoverPlace: popoverPlace, row: row)
    }

    func makeNSView(context: Context) -> NSScrollView {
        context.coordinator.scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coordinator = context.coordinator

        coordinator.row = row
        coordinator.actions = actions
        coordinator.headerActions = headerActions
        coordinator.outline.setAccessibilityLabel(label)
        coordinator.rowSize = context.environment.sidebarRowSize
        coordinator.scrollView.hasBarBelow = actions.hasBarBelow
        coordinator.select = { selection = $0 }
        coordinator.show(nodes, selection: selection)
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: OutlineCoordinator<Item, Row>) {
        coordinator.close()
    }
}

#Preview {
    struct Entry: Identifiable {
        let id: String
    }

    return OutlineRepresentable(
        nodes: [OutlineNode(Entry(id: "One")), OutlineNode(Entry(id: "Two"))],
        selection: .constant("One"),
        label: "Preview",
        actions: OutlineActions(),
        headerActions: nil,
        popoverPlace: OutlinePopoverPlace()
    ) { entry in
        Label(entry.id, systemImage: "terminal")
    }
    .frame(width: 220, height: 200)
}
