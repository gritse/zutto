//
//  ClipboardSheetText.swift
//  Zutto
//

import SwiftUI

/// What the clipboard's sheet shows of the text: read-only, selectable and scrolling,
/// or, for a password, hidden until the person reveals it.
struct ClipboardSheetText: View {
    let item: ClipboardSheetItem

    @State private var isRevealed = false

    var body: some View {
        if item.isConcealed && !isRevealed {
            HStack {
                Text(item.concealedText)
                    .foregroundStyle(.secondary)

                Spacer()

                Button("Reveal") { isRevealed = true }
            }
            .padding(8)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
        } else {
            ScrollView {
                Text(item.shownText)
                    .font(.body.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .frame(minHeight: 60, maxHeight: 280)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
            .accessibilityLabel("Clipboard contents")
        }
    }
}

#Preview("Text") {
    ClipboardSheetText(item: .sample())
        .padding()
}

#Preview("A password") {
    ClipboardSheetText(item: .sample(text: "hunter2", isConcealed: true))
        .padding()
}
