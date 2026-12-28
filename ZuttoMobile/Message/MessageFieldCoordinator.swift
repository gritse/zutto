//
//  MessageFieldCoordinator.swift
//  Zutto
//

import UIKit

/// Hears what the text view of the field for a message says.
final class MessageFieldCoordinator: NSObject, UITextViewDelegate {
    /// What the field shows now, and so what the view goes back to while it is locked, or left for another tab.
    var field: MessageField
    init(_ field: MessageField) {
        self.field = field
    }

    func textView(_ view: UITextView, shouldChangeTextInRanges ranges: [NSValue], replacementText text: String) -> Bool {
        if field.isLeft, !field.handle.isSettling {
            field.refused()
        }

        return !field.isLocked && !field.isLeft
    }

    func textViewDidChange(_ view: UITextView) {
        guard field.isLocked || field.isLeft else {
            (view as? MessageTextView)?.known = view.text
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
