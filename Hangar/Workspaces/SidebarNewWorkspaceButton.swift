//
//  SidebarNewWorkspaceButton.swift
//  Hangar
//

import SwiftUI

/// The "+" at the bottom of the sidebar, which adds a workspace while the window has no
/// toolbar to hold that button. The workspace is on this Mac: one on a machine is
/// asked for on the machine's header, or under File.
struct SidebarNewWorkspaceButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            // The padding is part of the label, so that all of it takes the click.
            Label("New Workspace", systemImage: "plus")
                .labelStyle(.iconOnly)
                .padding(10)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .help("New Workspace")
    }
}

#Preview {
    SidebarNewWorkspaceButton(action: {})
        .padding()
}
