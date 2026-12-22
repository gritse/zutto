//
//  DemoTabs.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// A few tabs to drag onto the sidebar's rows, as Zutto's tab strip has them.
struct DemoTabs: View {
    var body: some View {
        HStack {
            ForEach(1...3, id: \.self) { number in
                Text("tab \(number)")
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.quaternary, in: .capsule)
                    .draggable("tab \(number)")
                    .dragConfiguration(DragConfiguration(operationsWithinApp: .init(allowCopy: false, allowMove: true)))
                    .accessibilityIdentifier("tab \(number)")
            }
        }
    }
}

#Preview {
    DemoTabs()
        .padding()
}
