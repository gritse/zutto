//
//  ClipboardContext.swift
//  Zutto
//

/// What the window knows of a tab whose program asks for the clipboard, for
/// `clipboardReduce`.
nonisolated struct ClipboardContext: Equatable, Sendable {
    /// What the settings say of reads (`clipboard-read`).
    var read: ClipboardAccess

    /// What the settings say of writes (`clipboard-write`).
    var write: ClipboardAccess

    /// Whether the window shows the tab: only then is the clipboard looked at, and the
    /// sheet shown.
    var isShown: Bool

    func access(to kind: ClipboardKind) -> ClipboardAccess {
        switch kind {
        case .read: read
        case .write: write
        }
    }
}
