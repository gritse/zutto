//
//  FailedChangesBar.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// The changes that failed, as text under every page until they are put away: the
/// notice's sentence, and each change with what it was, why it failed and its own
/// sentence. Nothing shows while nothing failed.
struct FailedChangesBar: View {
    @Environment(ZuttoStore.self) private var store

    var body: some View {
        if let failed = store.failedChanges {
            VStack(alignment: .leading) {
                Text(failed.explanation)
                    .accessibilityIdentifier("failed changes")

                ForEach(failed.changes) { change in
                    Text("\(change.what.words), \(change.why.words): \(String(localized: change.explanation))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("failed change")
                }

                Button("Put Away") {
                    store.failedChanges = nil
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.bar)
        }
    }
}
