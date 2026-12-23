//
//  ClaudeImportCommandButton.swift
//  Zutto
//

import SwiftUI

/// The File menu's "Import Claude Code Sessions…", and under it, while it is greyed
/// out because this Mac's agent does not answer yet, why.
struct ClaudeImportCommandButton: View {
    let store: WorkspacesStore

    var body: some View {
        CommandButton(.importClaudeSessions, store: store)

        if let reason = store.claudeImportUnavailable {
            Text(reason)
        }
    }
}

#Preview {
    VStack {
        ClaudeImportCommandButton(store: .preview())
    }
    .padding()
}
