//
//  SetAsideNote.swift
//  Zutto
//

import SwiftUI

/// The line at the bottom of the sidebar that says where this Mac's workspaces of the
/// old view went: they are kept aside while background sessions are on, and come back
/// with `background-sessions = false`. The person dismisses it.
///
/// The note is short and never taller than `lineLimit` lines, whatever the width it is
/// asked about: the window's minimum height is made from it, and a note that wrapped a
/// word a line at a narrow width made the window taller than the screen. The whole
/// sentence is in its tooltip.
struct SetAsideNote: View {
    /// The most lines the note takes.
    static let lineLimit = 5

    /// The space above and below the note.
    static let verticalPadding: CGFloat = 6

    /// The whole sentence, which the tooltip shows and VoiceOver reads.
    static let explanation = String(localized: "Your earlier workspaces on this Mac are kept aside while background sessions are on; set background-sessions = false in the configuration to see them.")

    /// Dismisses the note.
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            // What to do first, so that a narrow sidebar never cuts it off.
            Text("Set background-sessions = false to see earlier workspaces.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(Self.lineLimit)
                .help(Self.explanation)
                .accessibilityLabel(Self.explanation)

            Spacer(minLength: 0)

            Button("Dismiss", systemImage: "xmark.circle.fill", action: dismiss)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, Self.verticalPadding)
    }
}

#Preview("Normal width") {
    SetAsideNote {}
        .frame(width: 220)
}

#Preview("Narrowest sidebar") {
    SetAsideNote {}
        .frame(width: 144)
}
