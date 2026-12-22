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

    /// A header's buttons.
    let actions: AnyView?

    /// What VoiceOver can do with the row, or `nil` for one that does not expand.
    let access: OutlineRowAccess?

    var body: some View {
        let metrics = OutlineRowMetrics(look.size)

        Group {
            if isHeader {
                OutlineHeader(row: accessibleRow, actions: actions, showsActions: look.showsActions)
            } else {
                accessibleRow
                    .labelStyle(OutlineLabelStyle(metrics: metrics) { look.iconFrame = $0 })
                    .modifier(OutlineRowText(metrics: metrics, isStrong: look.isSelected || look.isDropTarget))
            }
        }
        .coordinateSpace(.outlineRow)
        .environment(\.sidebarRowSize, look.size)
        .environment(\.backgroundProminence, look.isProminent ? .increased : .standard)
    }

    @ViewBuilder private var accessibleRow: some View {
        if let access {
            row
                .modifier(access)
        } else {
            row
        }
    }
}

nonisolated extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace {
    /// The row a view is in, from its top leading corner.
    static var outlineRow: NamedCoordinateSpace { .named("SidebarOutline.row") }
}

#Preview {
    let look = OutlineRowLook(size: .medium)

    VStack(alignment: .leading, spacing: 0) {
        OutlineRowRoot(row: Text("This Mac"), isHeader: true, look: look, actions: nil, access: nil)
        OutlineRowRoot(row: Label("Build server", systemImage: "terminal"), isHeader: false, look: look, actions: nil, access: nil)
    }
    .padding()
}
