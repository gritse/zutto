//
//  ClipboardSheet.swift
//  Zutto
//

import SwiftUI

/// The sheet that asks before a program in the shown tab reads or writes the
/// clipboard: what it would read, or write, with Deny (Esc), "Allow for This Tab" and
/// Allow (Return).
struct ClipboardSheet: View {
    let item: ClipboardSheetItem
    let answer: (ClipboardAnswer) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(item.title)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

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

            if let moreText = item.moreText {
                Text(moreText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Spacer()

                Button("Deny", role: .cancel) { answer(.deny) }
                    .keyboardShortcut(.cancelAction)

                Button("Allow for This Tab") { answer(.allowForTab) }

                Button("Allow") { answer(.allow) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(minWidth: 380, idealWidth: 480, maxWidth: 560)
    }
}

#Preview("A read") {
    ClipboardSheet(item: .sample()) { _ in }
}

#Preview("A write on a machine") {
    ClipboardSheet(item: .sample(.write, text: "git checkout -b feature/82", machine: "Playground")) { _ in }
}

#Preview("Long text") {
    ClipboardSheet(item: .sample(text: String(repeating: "0123456789 ", count: 2_000))) { _ in }
}
