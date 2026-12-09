//
//  NSPasteboard+FilePaths.swift
//  Hangar
//

import AppKit

extension NSPasteboard {
    /// What a terminal pastes when files are on the pasteboard, as Ghostty does: for each
    /// item, the path of its file shell-escaped, or else its text, joined with spaces.
    /// A file copied in Finder comes with its name as text, so the text alone would be
    /// only the name.
    ///
    /// `nil` when no item is a file: then the pasteboard's text is pasted as it always
    /// was, and an image with no file (a screenshot copied to the clipboard) pastes
    /// nothing, which leaves it to the program, as Claude Code reads it on ⌃V.
    var filePathsText: String? {
        let items = pasteboardItems ?? []
        let paths = items.map(\.filePath)

        guard paths.contains(where: { $0 != nil }) else {
            return nil
        }

        var words: [String] = []

        for (item, path) in zip(items, paths) {
            if let path {
                words.append(path.shellEscaped)
            } else if let text = item.string(forType: .string) {
                words.append(text)
            }
        }

        return words.joined(separator: " ")
    }
}

private extension NSPasteboardItem {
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
