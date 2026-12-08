//
//  TitlebarStyle.swift
//  Hangar
//

/// How the window's title bar looks, in the words of the `macos-titlebar-style` setting.
/// Ghostty's other values, `tabs` and `hidden`, are not among them.
nonisolated enum TitlebarStyle: String, CaseIterable, Sendable {
    /// See-through, with the terminal's background behind it and behind the tab strip.
    case transparent

    /// The system's own title bar.
    case native
}
