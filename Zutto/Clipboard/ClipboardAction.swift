//
//  ClipboardAction.swift
//  Zutto
//

nonisolated enum ClipboardAction: Equatable, Sendable {
    /// A program in the tab asked to read or write the clipboard.
    case asked(WorkspaceTab.ID, ClipboardAsk)

    /// The window looked at the clipboard for the tab's read of this number: its text,
    /// or `nil` when it has none.
    case looked(WorkspaceTab.ID, number: Int, text: String?)

    /// The person answered the tab's question of this number.
    case answered(WorkspaceTab.ID, number: Int, ClipboardAnswer)

    var tab: WorkspaceTab.ID {
        switch self {
        case .asked(let tab, _), .looked(let tab, _, _), .answered(let tab, _, _): tab
        }
    }
}
