//
//  ClipboardAction.swift
//  Zutto
//

nonisolated enum ClipboardAction: Equatable, Sendable {
    /// A program in the tab asked to read or write the clipboard, with what had the
    /// terminal's foreground then, when known.
    case asked(WorkspaceTab.ID, ClipboardAsk, asker: TerminalForeground?)

    /// The window looked at the clipboard for the tab's read of this number: its text,
    /// or `nil` when it has none, and whether it is marked as a password.
    case looked(WorkspaceTab.ID, number: Int, text: String?, isConcealed: Bool)

    /// The person answered the tab's question of this number.
    case answered(WorkspaceTab.ID, number: Int, ClipboardAnswer)

    /// The quiet after the person denied the tab's read of this number is over: its
    /// reads ask again.
    case refusingEnded(WorkspaceTab.ID, number: Int)

    var tab: WorkspaceTab.ID {
        switch self {
        case .asked(let tab, _, _), .looked(let tab, _, _, _), .answered(let tab, _, _), .refusingEnded(let tab, _): tab
        }
    }
}
