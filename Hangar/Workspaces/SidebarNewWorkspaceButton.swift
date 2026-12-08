//
//  SidebarNewWorkspaceButton.swift
//  Hangar
//

import SwiftUI

/// The "+" at the bottom of the sidebar, which adds a workspace while the window has no
/// toolbar to hold that button: the same round glass button as the "+" at the end of
/// the tab strip. The workspace is where the selected one is: one on another machine
/// is asked for with the "+" on the machine's header, or under File.
struct SidebarNewWorkspaceButton: View {
    /// How wide and tall the circle is: what the tab strip's "+" has.
    private static let diameter: CGFloat = 28

    let action: () -> Void

    var body: some View {
        RoundGlassButton(title: "New Workspace", systemImage: "plus", diameter: Self.diameter, action: action)
            .padding(8)
    }
}

#Preview {
    SidebarNewWorkspaceButton(action: {})
        .padding()
}
