//
//  ClaudeImportRow.swift
//  Hangar
//

import SwiftUI

/// One running Claude Code session in the import sheet: a checkbox, the session's name,
/// its folder, whether it is busy, and when it started. A click anywhere on the row
/// ticks it.
struct ClaudeImportRow: View {
    let session: RunningClaudeSession
    let isTicked: Bool
    let setTicked: (Bool) -> Void

    var body: some View {
        Button {
            setTicked(!isTicked)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isTicked ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(isTicked ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(session.title)
                        .lineLimit(1)

                    Text(session.folderLabel)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)

                    if !session.hasConversation {
                        Text("No conversation yet: Claude Code starts anew")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(session.isBusy ? "Busy" : "Idle")
                        .foregroundStyle(session.isBusy ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))

                    Text(session.startedAt, format: .relative(presentation: .named))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isTicked ? .isSelected : [])
    }
}

#Preview {
    VStack {
        ClaudeImportRow(session: .sample(1, name: "fix the build"), isTicked: true, setTicked: { _ in })
        ClaudeImportRow(session: .sample(2, folder: "/tmp", isBusy: true), isTicked: false, setTicked: { _ in })
    }
    .padding()
    .frame(width: 440)
}
