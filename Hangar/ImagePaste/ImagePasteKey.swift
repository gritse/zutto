//
//  ImagePasteKey.swift
//  Hangar
//

/// The key a paste came from: Hangar's own paste, or the one Claude Code reads an
/// image on from the clipboard of the machine it runs on.
nonisolated enum ImagePasteKey: Equatable, Sendable {
    /// ⌘V, Edit › Paste.
    case commandV

    /// ⌃V, which a program in the tab is sent otherwise.
    case controlV
}
