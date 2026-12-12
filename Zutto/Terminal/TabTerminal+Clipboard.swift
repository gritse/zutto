//
//  TabTerminal+Clipboard.swift
//  Zutto
//

import Foundation

extension TabTerminal {
    /// Reports a program's write of the clipboard, when its text is UTF-8: what is not
    /// text is dropped, as it always was.
    func reportClipboardWrite(_ content: Data) {
        guard let text = String(data: content, encoding: .utf8) else {
            return
        }

        clipboardAsked?(.write(text))
    }
}
