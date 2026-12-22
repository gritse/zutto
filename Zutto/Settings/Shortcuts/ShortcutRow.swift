//
//  ShortcutRow.swift
//  Zutto
//

import SwiftUI

/// One command with the field that records its keys, and a button that gives it its own
/// ones back while it has others.
struct ShortcutRow: View {
    let title: LocalizedStringResource
    let stroke: KeyStroke?
    let isChanged: Bool
    let record: (KeyStroke?) -> Void
    let reset: () -> Void

    var body: some View {
        HStack {
            Text(title)

            Spacer()

            if isChanged {
                Button("Back to Zutto’s Own Keys", systemImage: "arrow.uturn.backward", action: reset)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Back to Zutto’s own keys")
                    .accessibilityLabel(Text("Back to Zutto’s own keys for \(String(localized: title))"))
            }

            ShortcutRecorder(title: title, stroke: stroke, record: record)
                .frame(width: 130)
        }
    }
}

#Preview {
    ShortcutRow(title: "New Tab", stroke: KeyStroke(.character("t"), modifiers: .command), isChanged: true, record: { _ in }, reset: {})
        .padding()
}
