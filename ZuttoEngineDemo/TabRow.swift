//
//  TabRow.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// A tab as a row: what it is called, what its dot says and since when, and whether
/// Claude Code runs in it.
///
/// Since when is the system's own relative text, which ticks by itself. A row with it
/// is dragged as well as one with a fixed text: 40 drags of 40 followed the finger with
/// either (iOS 27.3).
struct TabRow: View {
    let label: String
    let signal: TabSignal?
    let since: Date?
    let runsClaudeCode: Bool

    var body: some View {
        VStack(alignment: .leading) {
            Text(label)

            HStack {
                Text(signal?.words ?? "no signal")

                if let since {
                    Text("since")
                    Text(since, style: .relative)
                }

                if runsClaudeCode {
                    Text("· Claude Code")
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .padding(.leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tab " + label)
    }
}
