//
//  ClipboardSheet.swift
//  Zutto
//

import SwiftUI

/// The sheet that asks before a program in the shown tab reads or writes the
/// clipboard: what it would read, or write, with Deny (Esc), "Allow for This Tab"
/// and Allow (⌘Return).
///
/// Return allows nothing: a program on another machine could time its question to
/// a Return the person types anyway. Allowing takes a click or ⌘Return, and nothing
/// is taken for a moment after the sheet appears (`armDelay`).
struct ClipboardSheet: View {
    /// Allow's key: never Return alone.
    static let allowKey = KeyboardShortcut(.return, modifiers: .command)

    /// Deny's key.
    static let denyKey = KeyboardShortcut.cancelAction

    /// How long after the sheet appears its buttons take nothing.
    static let armDelay = Duration.milliseconds(300)

    let item: ClipboardSheetItem
    let answer: (ClipboardAnswer) -> Void

    @State private var isArmed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(item.title)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            ClipboardSheetText(item: item)

            if let moreText = item.moreText {
                Text(moreText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Spacer()

                Button("Deny", role: .cancel) { answer(.deny) }
                    .keyboardShortcut(Self.denyKey)

                Button("Allow for This Tab") { answer(.allowForTab) }

                Button("Allow") { answer(.allow) }
                    .keyboardShortcut(Self.allowKey)
            }
            .disabled(!isArmed)
        }
        .padding(16)
        .frame(minWidth: 380, idealWidth: 480, maxWidth: 560)
        .task {
            await Self.waitToArm()
            isArmed = true
        }
    }

    private static func waitToArm() async {
        try? await Task.sleep(for: armDelay)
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
