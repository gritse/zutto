//
//  ImagePasteContext.swift
//  Hangar
//

/// What the window knows of a tab that images are pasted into, for `imagePasteReduce`.
nonisolated struct ImagePasteContext: Equatable, Sendable {
    /// Where its images go.
    var target: ImagePasteTarget

    /// Whether its program reports that it is Claude Code: only then is ⌃V taken.
    var runsClaudeCode: Bool

    /// Whether the window shows it: a note about it starts going away only then.
    var isShown: Bool
}
