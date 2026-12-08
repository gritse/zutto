//
//  WindowTitle.swift
//  Hangar
//

/// What the window's title bar reads, in the words of the `window-title` setting.
nonisolated enum WindowTitle: String, CaseIterable, Sendable {
    /// What the selected tab shows in the tab strip: its name, or else its terminal's
    /// title, or else its number or directory.
    case tab

    /// What the selected workspace is called.
    case workspace
}
