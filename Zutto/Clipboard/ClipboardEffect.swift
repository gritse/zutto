//
//  ClipboardEffect.swift
//  Zutto
//

nonisolated enum ClipboardEffect: Equatable, Sendable {
    /// Read the clipboard's text now and type the reply into the tab, without asking:
    /// the empty reply when it has none.
    case answer(WorkspaceTab.ID)

    /// Type the reply with this text into the tab: what the person was shown.
    case reply(WorkspaceTab.ID, String)

    /// Type the empty reply into the tab: the read is refused.
    case refuse(WorkspaceTab.ID)

    /// Replace the clipboard's text with this.
    case write(String)

    /// Read the clipboard's text now for the tab's read of this number, and answer
    /// with `looked`.
    case look(WorkspaceTab.ID, number: Int)

    /// Give the keyboard back to the tab's terminal.
    case focus(WorkspaceTab.ID)
}
