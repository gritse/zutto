//
//  OutlineHeaderButtonStyle.swift
//  SidebarOutline
//

import SwiftUI

/// A button in a group's header, as a sidebar's `List` has it: grey as the header's text,
/// and darker while it is pressed.
struct OutlineHeaderButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.isPressed ? .secondary : .tertiary)
            .contentShape(.rect)
    }
}

#Preview {
    Button("New Workspace", systemImage: "plus.circle") {}
        .labelStyle(.iconOnly)
        .buttonStyle(OutlineHeaderButtonStyle())
        .padding()
}
