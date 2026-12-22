//
//  DemoTabs.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// A few tabs to drag onto the sidebar's rows, dragged as those of Zutto's tab strip are:
/// out of a `reorderContainer`, which takes part in the drag. The order stays as it is.
struct DemoTabs: View {
    @State private var tabs = (1...3).map { DemoTab(id: $0) }

    var body: some View {
        HStack {
            ForEach(tabs) { tab in
                Text("tab \(tab.id)")
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.quaternary, in: .capsule)
                    .accessibilityIdentifier("tab \(tab.id)")
            }
            .reorderable()
        }
        .reorderContainer(for: DemoTab.self) { _ in }
        .dragContainer(for: DemoTab.self) { ids in
            ids.map { DemoTab(id: $0) }
        }
        .dragConfiguration(
            DragConfiguration(
                operationsWithinApp: .init(allowCopy: false, allowMove: true),
                operationsOutsideApp: .init(allowCopy: false)
            )
        )
    }
}

#Preview {
    DemoTabs()
        .padding()
}
