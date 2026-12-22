//
//  TodayPopoverList.swift
//  SidebarOutlineTests
//

import SwiftUI

/// Two rows in a sidebar's `List`, the second with a popover on the whole row or on its
/// icon, as Zutto had them.
struct TodayPopoverList: View {
    let isAtIcon: Bool

    var body: some View {
        List {
            Label("a", systemImage: "terminal")

            Label {
                Text("b")
            } icon: {
                Image(systemName: "terminal")
                    .popover(isPresented: .constant(isAtIcon), arrowEdge: .trailing) { content }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .popover(isPresented: .constant(!isAtIcon), arrowEdge: .trailing) { content }
        }
        .listStyle(.sidebar)
    }

    private var content: some View {
        Text("b")
            .padding()
    }
}

#Preview {
    TodayPopoverList(isAtIcon: true)
        .frame(width: 220, height: 200)
}
