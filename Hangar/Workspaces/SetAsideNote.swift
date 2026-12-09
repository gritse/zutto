//
//  SetAsideNote.swift
//  Hangar
//

import SwiftUI

/// The line at the bottom of the sidebar that says where this Mac's workspaces of the
/// old view went: they are kept aside while background sessions are on, and come back
/// with `background-sessions = false`. The person dismisses it.
struct SetAsideNote: View {
    /// Dismisses the note.
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Text("Your earlier workspaces on this Mac are kept aside while background sessions are on; set background-sessions = false to see them.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            Button("Dismiss", systemImage: "xmark.circle.fill", action: dismiss)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}

#Preview {
    SetAsideNote {}
        .frame(width: 220)
}
