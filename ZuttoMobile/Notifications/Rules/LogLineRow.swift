//
//  LogLineRow.swift
//  Zutto
//

#if DEBUG

import SwiftUI

/// A line of a machine's log: when, and what it decided.
struct LogLineRow: View {
    let line: LogLine

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let time = line.time {
                Text(verbatim: time)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Text(verbatim: line.text)
                .font(.subheadline)
        }
        .textSelection(.enabled)
        .accessibilityElement(children: .combine)
    }
}

#endif
