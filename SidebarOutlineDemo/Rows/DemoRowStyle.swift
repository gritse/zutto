//
//  DemoRowStyle.swift
//  SidebarOutlineDemo
//

import SidebarOutline
import SwiftUI

/// Zutto's own row style, with the count as a `List` draws it in today's list and as the
/// outline draws it in ours.
struct DemoRowStyle: ViewModifier {
    let count: Int?
    let isInOutline: Bool

    func body(content: Content) -> some View {
        content
            .sidebarRowStyle(count: isInOutline ? nil : count)
            .outlineBadge(isInOutline ? count.map { Text($0, format: .number).bold() } : nil)
    }
}

#Preview {
    Label("Work", systemImage: "terminal")
        .modifier(DemoRowStyle(count: 2, isInOutline: true))
        .padding()
        .frame(width: 220)
}
