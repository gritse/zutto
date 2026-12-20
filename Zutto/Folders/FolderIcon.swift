//
//  FolderIcon.swift
//  Zutto
//

import SwiftUI

/// The icon of a folder in the sidebar: a grey folder at a workspace's icon's size,
/// with the most urgent dot of its workspaces on its corner while it is collapsed, as
/// a workspace's icon has its tabs'. Grey, so that it reads as neither a workspace nor
/// a group's header.
struct FolderIcon: View {
    /// What the dot says, or `nil` for no dot.
    let signal: TabSignal?

    var body: some View {
        // Decoration: the folder says nothing its name does not.
        Image(systemName: "folder")
            .imageScale(.medium)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
            .signalDotOnCorner(signal)
            // The dot at the scale a workspace's row draws its own at; the folder keeps
            // its own scale, set on it.
            .imageScale(.large)
    }
}

#Preview {
    HStack(spacing: 16) {
        FolderIcon(signal: nil)
        FolderIcon(signal: .needsInput)
        FolderIcon(signal: .finished)
        WorkspaceIcon(kind: .symbol("terminal"), signal: .needsInput)
    }
    .padding()
}
