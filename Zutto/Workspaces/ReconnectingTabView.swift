//
//  ReconnectingTabView.swift
//  Zutto
//

import SwiftUI

/// A tab that waits for its machine to be reached again: its last screen, dimmed and
/// taking no clicks, with the note over it, and Reconnect when the note offers it.
/// The terminal refuses typing by itself meanwhile (`TabsEffect.refuseTyping`).
struct ReconnectingTabView: View {
    let note: WorkspaceNote
    let terminal: (any TabTerminal)?
    let config: Config

    /// Tries the tab's Mac again.
    var reconnect: (() -> Void)?

    var body: some View {
        ShellView(terminal: terminal, config: config)
            .opacity(0.35)
            .allowsHitTesting(false)
            .overlay {
                VStack(spacing: 12) {
                    if reconnect == nil {
                        ProgressView()
                            .controlSize(.small)
                    }

                    Text(note.linkedText)
                        .foregroundStyle(Color(nsColor: config.foreground))
                        .multilineTextAlignment(.center)

                    if let reconnect {
                        Button("Reconnect", action: reconnect)
                    }
                }
                .padding()
                .background(Color(nsColor: config.background).opacity(0.85), in: .rect(cornerRadius: 8))
            }
    }
}

#Preview {
    ReconnectingTabView(note: .reconnecting(machine: "Work"), terminal: nil, config: Config())
        .frame(width: 500, height: 300)
}
