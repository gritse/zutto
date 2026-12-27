//
//  MessageDraft.swift
//  Zutto
//

import Foundation
import ZuttoEngine

/// What the person writes to the program in a tab, until it is sent.
struct MessageDraft: Equatable {
    var text = "" {
        didSet {
            if text != oldValue {
                cameBack = false
            }
        }
    }

    /// Whether the field is there, in place of the row of keys.
    private(set) var isOpen = false

    /// Whether the field is to have the keyboard as it comes: when the person opened it, and
    /// not when its tab is only shown again.
    private(set) var wantsKeyboard = false

    /// Whether the text was sent already, and may not have arrived.
    private(set) var cameBack = false

    var isBlank: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    mutating func open() {
        isOpen = true
        wantsKeyboard = true
    }

    /// The field goes, and what was written stays for the next time.
    mutating func close() {
        isOpen = false
        wantsKeyboard = false
    }

    mutating func gotKeyboard() {
        wantsKeyboard = false
    }

    /// The message was handed over. The field stays, for the next one.
    mutating func sent() {
        text = ""
    }

    /// Puts a message back that may not have arrived, never over what was written since.
    ///
    /// - Returns: Whether it did.
    mutating func takeBack(_ input: DoubtfulInput?) -> Bool {
        guard case .message(let message) = input, isBlank else {
            return false
        }

        text = message
        cameBack = true
        isOpen = true

        return true
    }
}
