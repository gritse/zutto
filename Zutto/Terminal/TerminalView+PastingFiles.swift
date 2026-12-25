//
//  TerminalView+PastingFiles.swift
//  Zutto
//

import AppKit
import SwiftTerm

extension TerminalView {
    /// Pastes the files on the pasteboard as their paths (`NSPasteboard.filePaste`),
    /// as a paste: bracketed when the program asked for that. Returns `false`, and
    /// pastes nothing, when no file is on it, so the view pastes the text as SwiftTerm
    /// does.
    ///
    /// A paste that is refused, as a file's name cannot be pasted, pastes nothing and
    /// says so with a beep. It returns `true` all the same: the pasteboard's text is
    /// the file's name, and must not be pasted in its place.
    ///
    /// - Parameter beep: What says that nothing was pasted; a test hands in its own.
    func pasteFiles(from pasteboard: NSPasteboard, beep: () -> Void = { NSSound.beep() }) -> Bool {
        switch pasteboard.filePaste {
        case nil:
            return false

        case .refused:
            beep()

        case .paths(let text):
            pasteText(text)
        }

        return true
    }
}
