//
//  MessageFieldHandle.swift
//  Zutto
//

import UIKit

/// The way from a screen to the text view of its field for a message, for what has to happen
/// at once and in one order: who has the keyboard, and the end of what is being written.
@MainActor
final class MessageFieldHandle {
    private weak var view: MessageTextView?

    /// Whether the field is to have the keyboard once its text view is in a window.
    private var wantsKeyboard = false

    /// Whether what is being written is being ended (`settle`): what the system changes then, as a correction it had
    /// offered, is nothing the person typed.
    private(set) var isSettling = false

    var hasKeyboard: Bool {
        view?.isFirstResponder == true
    }

    func holds(_ view: MessageTextView) {
        self.view = view

        // Not at once: SwiftUI puts the view into the window in the middle of an update, and draws the same screen
        // as the keyboard moves. An update within an update may come to no end.
        view.onWindow = { [weak self] in
            Task {
                if self?.wantsKeyboard == true {
                    self?.takeKeyboard()
                }
            }
        }
    }

    /// The keyboard goes to the field from whatever has it; under a sheet, once that is gone.
    func takeKeyboard() {
        guard let view, view.window != nil else {
            wantsKeyboard = true

            return
        }

        wantsKeyboard = false
        view.takeKeyboard()
    }

    /// The keyboard goes away and stays away, while the field is not seen; what was written
    /// stays.
    func keepKeyboardAway(_ isAway: Bool) {
        view?.keepsKeyboardAway = isAway

        if isAway {
            wantsKeyboard = false
            view?.owesItself = []
            _ = view?.resignFirstResponder()
        }
    }

    /// Ends what is being written, and only then has its text used.
    ///
    /// The field gives up the keyboard for it and has it back in the same turn: text that is
    /// taken out of the view while a word is only proposed, or a dictation goes on, comes back
    /// or stays behind. `unmarkText()` in its place does not do.
    ///
    /// - Parameter use: Takes the text, and answers what is in the field from now on.
    func settle(_ use: (String) -> String) {
        guard let view else {
            return
        }

        let hadKeyboard = view.isFirstResponder

        isSettling = true
        defer { isSettling = false }

        view.endWriting()

        let left = use(view.text)

        view.replace(with: left)

        if hadKeyboard {
            view.goOnWriting()
        }
    }
}
