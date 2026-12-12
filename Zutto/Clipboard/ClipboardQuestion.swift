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

    /// Whether the clipboard marked its text as a password (`org.nspasteboard.ConcealedType`):
    /// the sheet hides it until the person reveals it.
    var isConcealed = false

    /// The selection the reply names, the latest read's.
    var selection = "c"

    /// What had the terminal's foreground when the program asked.
    var asker: TerminalForeground?

    /// Whether its tab asks for attention for it, as for a program that needs input:
    /// from when it has something to show, or at once in a tab that is not shown. A
    /// read in the shown tab whose clipboard has no text is refused with no sound.
    var asksForAttention = false

    /// Whether the sheet may show it: it has its text.
    var isReady: Bool {
        text != nil
    }

    func reader(in tab: WorkspaceTab.ID) -> ClipboardReader {
        ClipboardReader(tab: tab, selection: selection, asker: asker, checksFirst: true)
    }
}
