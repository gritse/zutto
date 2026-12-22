//
//  OutlineRowRoot.swift
//  SidebarOutline
//

import SwiftUI

/// The root of a row's SwiftUI view: the row as the outline is handed it, in the
/// surroundings a sidebar's `List` gives its rows.
struct OutlineRowRoot<Row: View>: View {
    let row: Row
    let isHeader: Bool
    let look: OutlineRowLook

    /// Collapses or expands the row, or `nil` for a row that does neither.
    let toggle: (() -> Void)?

    var body: some View {
        let metrics = OutlineRowMetrics(look.size)

        Group {
            if isHeader {
                row
                    .modifier(OutlineHeaderText())
            } else {
                row
                    .labelStyle(OutlineLabelStyle(metrics: metrics))
                    .modifier(OutlineRowText(metrics: metrics, isStrong: look.isSelected || look.isDropTarget))
            }
        }
        .modifier(OutlineRowAccess(toggle: toggle))
        .environment(\.sidebarRowSize, look.size)
        .environment(\.backgroundProminence, look.isProminent ? .increased : .standard)
    }
}

#Preview {
    let look = OutlineRowLook(size: .medium)

    VStack(alignment: .leading, spacing: 0) {
        OutlineRowRoot(row: Text("This Mac"), isHeader: true, look: look, toggle: nil)
        OutlineRowRoot(row: Label("Build server", systemImage: "terminal"), isHeader: false, look: look, toggle: nil)
    }
    .padding()
}
