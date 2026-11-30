//
//  ClaudeImportSheet.swift
//  Hangar
//

import SwiftUI

/// The sheet "Import Claude Code Sessions": the sessions that run outside Hangar, each
/// with a checkbox, under a warning that they keep running where they are.
struct ClaudeImportSheet: View {
    let claudeImport: ClaudeImport

    let setTicked: (RunningClaudeSession.ID, Bool) -> Void
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Import Claude Code Sessions")
                .font(.headline)

            content
                .frame(maxWidth: .infinity, minHeight: 120)

            HStack {
                Spacer()

                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)

                Button("Import", action: confirm)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!claudeImport.canImport)
            }
        }
        .padding(16)
        .frame(width: 480)
    }

    @ViewBuilder private var content: some View {
        switch claudeImport.phase {
        case .probing, .loading:
            ProgressView()

        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.secondary)

        case .loaded where claudeImport.isEmpty:
            Text("No Claude Code sessions are running.")
                .foregroundStyle(.secondary)

        case .loaded:
            VStack(alignment: .leading, spacing: 10) {
                Label(
                    "These sessions keep running where they are. Quit them there after importing, so that two Claude Code processes do not write to one conversation.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .symbolRenderingMode(.multicolor)
                .font(.callout)

                ForEach(claudeImport.sessions) { session in
                    ClaudeImportRow(session: session, isTicked: claudeImport.ticked.contains(session.id)) {
                        setTicked(session.id, $0)
                    }
                }
            }
        }
    }
}

#Preview("Sessions") {
    ClaudeImportSheet(
        claudeImport: ClaudeImport(
            phase: .loaded,
            sessions: [.sample(1, name: "fix the build"), .sample(2, folder: "/tmp", isBusy: true)],
            ticked: [RunningClaudeSession.sampleID(1)]
        ),
        setTicked: { _, _ in },
        confirm: {},
        cancel: {}
    )
}

#Preview("None") {
    ClaudeImportSheet(claudeImport: ClaudeImport(phase: .loaded), setTicked: { _, _ in }, confirm: {}, cancel: {})
}

#Preview("Loading") {
    ClaudeImportSheet(claudeImport: ClaudeImport(), setTicked: { _, _ in }, confirm: {}, cancel: {})
}

#Preview("Failed") {
    ClaudeImportSheet(
        claudeImport: ClaudeImport(phase: .failed(message: "Claude Code was not found on this Mac.")),
        setTicked: { _, _ in },
        confirm: {},
        cancel: {}
    )
}
