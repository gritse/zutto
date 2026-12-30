//
//  AwaitedTab.swift
//  Zutto
//

import ZuttoEngine

/// The tab a notification led to, until it is known whether it is still there: whoever came for
/// a tab that was closed meanwhile is told so, and nobody else is.
struct AwaitedTab: Equatable {
    /// `nil` once that is known, or the person left the tab.
    private(set) var id: WorkspaceTab.ID?

    init(_ id: WorkspaceTab.ID?) {
        self.id = id
    }

    /// Takes what covers the tab's terminal, and whether the tab is still open.
    ///
    /// - Returns: Whether the tab was closed before the person saw it.
    mutating func look(at cover: TerminalCover?, isOpen: Bool) -> Bool {
        guard id != nil else {
            return false
        }

        // First, as the screen of a tab that is gone closes by itself.
        if cover == .gone {
            id = nil

            return true
        }

        if case .reconnecting = cover, isOpen {
            return false
        }

        id = nil

        return false
    }
}
