//
//  MessageLine.swift
//  Zutto
//

import SwiftUI

/// The field for a message with what it says while it is empty: whom the message is for, or
/// that a command is written.
struct MessageLine: View {
    @Binding var text: String

    /// Whether Claude Code reads it, and not a shell.
    let isProse: Bool

    /// Whether it is the demo's own assistant that reads it, which is nobody's product.
    var isDemo = false

    let isLocked: Bool
    var isLeft = false
    let handle: MessageFieldHandle
    let gotKeyboard: () -> Void
    var refused: () -> Void = {}

    var body: some View {
        let prompt = !isProse ? String(localized: "Command") : isDemo ? String(localized: "Message") : String(localized: "Message Claude")

        MessageField(
            text: $text,
            prompt: prompt,
            isProse: isProse,
            isLocked: isLocked,
            isLeft: isLeft,
            handle: handle,
            gotKeyboard: gotKeyboard,
            refused: refused
        )
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text(prompt)
                        .foregroundStyle(Color(.placeholderText))
                        .lineLimit(1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

#Preview {
    @Previewable @State var text = ""

    MessageLine(text: $text, isProse: true, isLocked: false, handle: MessageFieldHandle()) {}
        .fixedSize(horizontal: false, vertical: true)
        .padding()
}
