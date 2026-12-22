//
//  OutlineHeaderArrowStyle.swift
//  SidebarOutline
//

import SwiftUI

/// The arrow of a group's header, as a sidebar's `List` has it: grey, and darker while it is
/// pressed.
struct OutlineHeaderArrowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.isPressed ? .primary : .secondary)
    }
}

#Preview {
    Button {} label: {
        Image(systemName: "chevron.down")
    }
    .buttonStyle(OutlineHeaderArrowStyle())
    .padding()
}
