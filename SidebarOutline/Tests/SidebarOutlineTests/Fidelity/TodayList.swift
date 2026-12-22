//
//  TodayList.swift
//  SidebarOutlineTests
//

import SwiftUI
@testable import SidebarOutline

/// A sidebar's `List` of groups, with folders as Zutto had them.
struct TodayList: View {
    let nodes: [OutlineNode<Entry>]

    var body: some View {
        List(selection: .constant("a1" as String?)) {
            ForEach(nodes, id: \.item.id) { group in
                Section(isExpanded: .constant(group.isExpanded)) {
                    TodayListRows(nodes: group.children)
                } header: {
                    ListedRow(entry: group.item)
                }
            }
        }
        .listStyle(.sidebar)
    }
}

#Preview {
    TodayList(nodes: nodes([.group("This Mac", ["w1", "A" + ["a1"]])]))
        .frame(width: 220, height: 300)
}
