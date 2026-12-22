//
//  TodayListRows.swift
//  SidebarOutlineTests
//

import SwiftUI
@testable import SidebarOutline

/// The rows of one parent in a `List`, a folder's in a disclosure group.
struct TodayListRows: View {
    let nodes: [OutlineNode<Entry>]

    var body: some View {
        ForEach(nodes, id: \.item.id) { node in
            if node.isExpandable {
                DisclosureGroup(isExpanded: .constant(node.isExpanded)) {
                    TodayListRows(nodes: node.children)
                } label: {
                    ListedRow(entry: node.item)
                }
            } else {
                ListedRow(entry: node.item)
            }
        }
    }
}

#Preview {
    List {
        TodayListRows(nodes: nodes(["w1", "A" + ["a1"]]))
    }
    .frame(width: 220, height: 300)
}
