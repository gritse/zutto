//
//  ClipboardEffect.swift
//  Zutto
//

nonisolated enum ClipboardEffect: Equatable, Sendable {
    /// Read the clipboard's text now and type the reply into the reader's tab: the
    /// empty reply when it has none.
    case answer(ClipboardReader)

    /// Type the reply with this text into the reader's tab: what the person was shown.
    case reply(ClipboardReader, String)

    /// Type the empty reply into the reader's tab: the read is refused.
    case refuse(ClipboardReader)

    /// Replace the clipboard's text with this.
    case write(String)

    /// Read the clipboard's text now for the tab's read of this number, and answer
    /// with `looked`.
    case look(WorkspaceTab.ID, number: Int)

    /// Give the keyboard back to the tab's terminal.
    case focus(WorkspaceTab.ID)

    /// Answer with `refusingEnded` once the quiet after a denied read is over.
    case endRefusing(WorkspaceTab.ID, number: Int)
}
