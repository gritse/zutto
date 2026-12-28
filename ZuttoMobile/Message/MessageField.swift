//
//  MessageField.swift
//  Zutto
//

import SwiftUI

/// The field for a message, of one to five lines, with corrections, dictation and what else
/// the system has for text.
///
/// It is a text view of our own, and not SwiftUI's field: what is being written has to be ended,
/// read and taken out in one turn (`MessageFieldHandle.settle`), and SwiftUI's leaves a
/// dictated text standing in it that the message was already sent with.
struct MessageField: UIViewRepresentable {
    @Binding var text: String

    let prompt: String

    /// Whether prose is written, and not a command.
    let isProse: Bool

    /// Whether the text stays as it is, as while it is on its way. The keyboard stays, too.
    let isLocked: Bool

    /// Whether another tab is on its way into this one's place: nothing changes either, and it looks as it did.
    var isLeft = false

    let handle: MessageFieldHandle
    let gotKeyboard: () -> Void

    /// Called for letters that did not count, as the person has turned to another tab.
    var refused: () -> Void = {}

    func makeCoordinator() -> MessageFieldCoordinator {
        MessageFieldCoordinator(self)
    }

    func makeUIView(context: Context) -> MessageTextView {
        let view = MessageTextView()

        view.delegate = context.coordinator
        view.replace(with: text)
        handle.holds(view)

        return view
    }

    func updateUIView(_ view: MessageTextView, context: Context) {
        context.coordinator.field = self

        view.prompt = prompt
        view.isLocked = isLocked
        view.write(prose: isProse)

        // Only what was changed elsewhere, as by a message that came back or was sent: what
        // the view has and did not tell of is not written over.
        if view.known != text {
            view.replace(with: text)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView view: MessageTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0, width.isFinite else {
            return nil
        }

        return CGSize(width: width, height: view.height(in: width))
    }
}

#Preview {
    @Previewable @State var text = "run the tests"

    MessageField(text: $text, prompt: "Message Claude", isProse: true, isLocked: false, handle: MessageFieldHandle()) {}
        .fixedSize(horizontal: false, vertical: true)
        .padding()
}
