//
//  MessageFieldCoordinator.swift
//  Zutto
//

import UIKit

/// Hears what the text view of the field for a message says.
final class MessageFieldCoordinator: NSObject, UITextViewDelegate {
    /// What the field shows now, and so what the view goes back to while it is locked.
    var field: MessageField

    /// The text as the view and what it is written into agreed on last.
    var known: String

    init(_ field: MessageField) {
        self.field = field
        known = field.text
    }

    func textView(_ view: UITextView, shouldChangeTextInRanges ranges: [NSValue], replacementText text: String) -> Bool {
        !field.isLocked
    }

    func textViewDidChange(_ view: UITextView) {
        guard field.isLocked else {
            known = view.text
            field.text = view.text

            return
        }

        // A keyboard that composes words, and a dictation, do not ask before.
        if view.text != field.text {
            view.text = field.text
        }
    }

    func textViewDidBeginEditing(_ view: UITextView) {
        field.gotKeyboard()
    }
}
