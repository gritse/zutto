//
//  SidebarRowStyle.swift
//  Zutto
//

import SidebarOutline
import SwiftUI

/// What a workspace's row and a folder's row share in the sidebar: the whole width,
/// a little more height than a plain sidebar row, to make it an easier target, and the
/// count of tabs that need the person at the trailing edge, as the system's own count
/// for a row (`outlineBadge`), gray, in the bold Mail has its unread count in.
struct SidebarRowStyle: ViewModifier {
    /// The count, or `nil` for none: no zero is shown.
    let count: Int?

    /// How much taller the row is than a plain sidebar row.
    private static let extraHeight: CGFloat = 6

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Self.extraHeight / 2)
            .outlineBadge(count.map { Text($0, format: .number).bold() })
    }
}

extension View {
    /// Lays the row out as the sidebar's rows are, with a count of tabs that need the
    /// person, or none.
    func sidebarRowStyle(count: Int?) -> some View {
        modifier(SidebarRowStyle(count: count))
    }
}

#Preview {
    VStack {
        Label("Work", systemImage: "terminal").sidebarRowStyle(count: 2)
        Label("Infra", systemImage: "folder").sidebarRowStyle(count: nil)
    }
    .padding()
    .frame(width: 220)
}
