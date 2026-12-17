//
//  WorkspaceNoteView.swift
//  Zutto
//

import SwiftUI

/// What the window shows in place of a tab's terminal while a workspace on another
/// machine has none to show: a note, on the terminal's background.
struct WorkspaceNoteView: View {
    let note: WorkspaceNote
    let config: Config

    var body: some View {
        Text(note.linkedText)
            // The terminal's own text color, toned down, as the note of a detached tab is.
            .foregroundStyle(Color(nsColor: config.foreground).opacity(0.6))
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: config.background))
    }
}

#Preview("Connecting") {
    WorkspaceNoteView(note: .connecting(machine: "Playground"), config: Config())
        .frame(width: 500, height: 300)
}

#Preview("Not reached") {
    WorkspaceNoteView(note: .waiting(machine: "Playground", .agentUnreachable(.programNotFound)), config: Config(values: ["background": ["#1f1f24"], "foreground": ["#dddddd"]]))
        .frame(width: 500, height: 300)
}
