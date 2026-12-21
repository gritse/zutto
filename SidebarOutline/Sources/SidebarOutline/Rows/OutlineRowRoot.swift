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
        .environment(\.sidebarRowSize, look.size)
        .environment(\.backgroundProminence, look.isProminent ? .increased : .standard)
    }
}
