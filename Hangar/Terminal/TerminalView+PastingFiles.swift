//
//  TerminalView+PastingFiles.swift
//  Hangar
//

import AppKit
import SwiftTerm

extension TerminalView {
    /// Pastes the files on the pasteboard as their paths (`NSPasteboard.filePathsText`),
    /// as a paste: bracketed when the program asked for that. Returns `false`, and
    /// pastes nothing, when no file is on it, so the view pastes the text as SwiftTerm
    /// does.
    func pasteFiles(from pasteboard: NSPasteboard) -> Bool {
        guard let text = pasteboard.filePathsText else {
            return false
        }

        pasteText(text)

        return true
    }
}
