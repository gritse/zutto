//
//  OutlineButtonStyle.swift
//  SidebarOutline
//

import SwiftUI

/// A button in a row, as a sidebar's `List` has those of a group's header: grey as the
/// header's text, and darker while it is pressed.
struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.isPressed ? .secondary : .tertiary)
            .contentShape(.rect)
    }
}

#Preview {
    Button("New Workspace", systemImage: "plus.circle") {}
        .labelStyle(.iconOnly)
        .buttonStyle(OutlineButtonStyle())
        .padding()
}
