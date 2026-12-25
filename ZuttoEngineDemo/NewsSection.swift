//
//  NewsSection.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// The tabs of all connected machines together: how many there are and what they
/// say, and those with news, the most urgent first.
struct NewsSection: View {
    let counts: TabCounts
    let tabs: [WorkspaceTab]

    var body: some View {
        Section("Tabs With News") {
            CountsLine(counts: counts)
                .accessibilityIdentifier("all counts")

            if tabs.isEmpty {
                Text("None")
                    .foregroundStyle(.secondary)
            }

            ForEach(tabs) { tab in
                TabLink(tab: tab)
            }
        }
    }
}
