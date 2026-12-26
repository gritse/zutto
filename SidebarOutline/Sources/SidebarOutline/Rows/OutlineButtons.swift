//
//  OutlineButtons.swift
//  SidebarOutline
//

import SwiftUI

/// The buttons that show in a row while the pointer is on it: icons alone, of the size and
/// the grey a sidebar's `List` gives those of a group's header, in any row.
struct OutlineButtons: View {
    /// From one button to the next.
    static let spacing: CGFloat = 8

    /// From what is before the buttons to the first of them, in a row that is no header. Less
    /// than before a badge, as an icon has some room of its own around it.
    static let spaceBefore: CGFloat = 4

    let actions: AnyView

    var body: some View {
        actions
            .labelStyle(.iconOnly)
            .buttonStyle(OutlineButtonStyle())
            .font(OutlineHeaderText.font)
    }
}

#Preview {
    HStack(spacing: OutlineButtons.spacing) {
        OutlineButtons(actions: AnyView(Button("New Workspace", systemImage: "plus.circle") {}.imageScale(.large)))
    }
    .padding()
}
