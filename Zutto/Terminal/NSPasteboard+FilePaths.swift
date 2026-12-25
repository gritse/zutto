//
//  NSPasteboard+FilePaths.swift
//  Zutto
//

import AppKit

/// What a paste is when files are on the pasteboard.
nonisolated enum FilePaste: Equatable, Sendable {
    /// The files' paths, as one text to paste.
    case paths(String)

    /// Nothing: a file's path has a control character in it that no backslash keeps
    /// in one word of a shell's line (`String.hasControlCharacterBesidesATab`).
    case refused
}

extension NSPasteboard {
    /// What a terminal pastes when files are on the pasteboard, as Ghostty does: for each
    /// item, the path of its file shell-escaped, or else its text, joined with spaces.
    /// A file copied in Finder comes with its name as text, so the text alone would be
    /// only the name.
    ///
    /// One file whose path has a control character other than a tab refuses the whole
    /// paste, the other files' paths too: a line break in a name would end the shell's
    /// line there and have the rest of the name read as a command, and half of what
    /// was copied is not what the person pasted. A tab is escaped as before.
    ///
    /// `nil` when no item is a file: then the pasteboard's text is pasted as it always
    /// was, and an image with no file (a screenshot copied to the clipboard) pastes
    /// nothing, which leaves it to the program, as Claude Code reads it on ⌃V.
    var filePaste: FilePaste? {
        let items = pasteboardItems ?? []
        let paths = items.map(\.filePath)

        guard paths.contains(where: { $0 != nil }) else {
            return nil
        }

        guard !paths.contains(where: { $0?.hasControlCharacterBesidesATab == true }) else {
            return .refused
        }

        var words: [String] = []

        for (item, path) in zip(items, paths) {
            if let path {
                words.append(path.shellEscaped)
            } else if let text = item.string(forType: .string) {
                words.append(text)
            }
        }

        return .paths(words.joined(separator: " "))
    }
}

extension NSPasteboardItem {
    /// The absolute path of the file the item holds, if it holds one.
    var filePath: String? {
        guard let list = propertyList(forType: .fileURL),
              let url = NSURL(pasteboardPropertyList: list, ofType: .fileURL) as URL?,
              url.isFileURL else {
            return nil
        }

        return url.path
    }
}
