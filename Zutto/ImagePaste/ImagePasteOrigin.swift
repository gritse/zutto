//
//  ImagePasteOrigin.swift
//  Zutto
//

/// What a paste came from: Zutto's own paste, the key Claude Code reads an image on
/// from the clipboard of the machine it runs on, or a drop.
nonisolated enum ImagePasteOrigin: Equatable, Sendable {
    /// ⌘V, Edit › Paste.
    case commandV

    /// ⌃V, which a program in the tab is sent otherwise.
    case controlV

    /// Something dropped onto the terminal: ⌘V with what was dragged in place of the
    /// clipboard.
    case drop
}
