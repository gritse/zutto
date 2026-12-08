//
//  EndedTabView.swift
//  Hangar
//

import HangarRelay
import SwiftUI

/// What the window shows in place of a catalog's tab whose session ended: why, and a
/// button that starts it again, in its directory, bringing back what ran in it as the
/// settings say.
struct EndedTabView: View {
    let ended: EndedTab

    let config: Config

    /// Has the agent start the session again: the tab attaches once it listens.
    let startAgain: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text(ended.text)
                // The terminal's own text color, toned down, as a detached tab's note.
                .foregroundStyle(Color(nsColor: config.foreground).opacity(0.6))
                .multilineTextAlignment(.center)

            if let wait = ended.waitText {
                Text(wait)
                    .font(.callout)
                    .foregroundStyle(Color(nsColor: config.foreground).opacity(0.6))
            }

            Button("Start Again", action: startAgain)
                .disabled(!ended.canStartAgain)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: config.background))
    }
}

#Preview {
    EndedTabView(ended: EndedTab(tab: WorkspaceTab.ID(workspace: 1, number: 1), reason: .lost), config: Config(), startAgain: {})
        .frame(width: 500, height: 300)
}
