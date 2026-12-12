//
//  ClipboardSheetItem+Samples.swift
//  Zutto
//

nonisolated extension ClipboardSheetItem {
    /// A read in a tab on this Mac, or on the machine named.
    static func sample(
        _ kind: ClipboardKind = .read,
        text: String = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5 me@mac",
        machine: String? = nil,
        isConcealed: Bool = false,
        tabLabel: String = "nvim notes.md"
    ) -> ClipboardSheetItem {
        ClipboardSheetItem(
            tab: WorkspaceTab.ID(workspace: 1, number: 1),
            question: ClipboardQuestion(number: 1, kind: kind, text: text, isConcealed: isConcealed),
            tabLabel: tabLabel,
            machine: machine
        )
    }
}
