//
//  ClipboardQuestion.swift
//  Zutto
//

/// A program's read or write that waits for the person to decide.
nonisolated struct ClipboardQuestion: Equatable, Sendable {
    /// Its number in its tab: a newer question has a higher one, so that an answer to
    /// an older one, or a key on its way to a sheet that went, decides nothing else.
    let number: Int

    let kind: ClipboardKind

    /// The text that is shown, and sent or written when the person allows it: for a
    /// write, what the program wants written; for a read, what the clipboard had when
    /// the window last looked, while its tab is shown. `nil` for a read not looked at.
    var text: String?

    /// Whether the window was asked to look at the clipboard for this read, and has not
    /// answered yet.
    var isLookedFor = false

    /// Whether the sheet may show it: it has its text.
    var isReady: Bool {
        text != nil
    }
}
