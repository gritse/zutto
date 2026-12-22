//
//  OutlinePopoverContent.swift
//  SidebarOutline
//

import SwiftUI

/// The content of a popover in the surroundings of what it points at: one on a row's icon
/// has the icon's font, scale and colours, as with a `.popover` on the icon in a `List`.
struct OutlinePopoverContent<Content: View>: View {
    let isAtIcon: Bool
    let content: Content

    @Environment(\.sidebarRowSize) private var size

    var body: some View {
        if isAtIcon {
            content
                .modifier(OutlineIconStyle())
                .font(Font(OutlineRowMetrics(size).font as CTFont))
        } else {
            content
        }
    }
}

#Preview {
    OutlinePopoverContent(isAtIcon: true, content: Label("Star", systemImage: "star"))
        .padding()
}
