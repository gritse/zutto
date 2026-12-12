//
//  ClipboardReader.swift
//  Zutto
//

/// Whom a read's reply is for: the tab, the selection it asked for, and what had its
/// terminal's foreground when it asked.
nonisolated struct ClipboardReader: Equatable, Sendable {
    let tab: WorkspaceTab.ID
    let selection: String

    /// What had the terminal's foreground when the program asked, `nil` when not known.
    let asker: TerminalForeground?

    /// Whether the reply first checks that the program still reads: one that comes
    /// after a wait, when the program may have given up and left its shell at the
    /// prompt, which would take the reply as typed. One given at once does not.
    let checksFirst: Bool
}
