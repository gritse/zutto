//
//  RelayedTerminalView+Delegate.swift
//  Zutto
//

import AppKit
import SwiftTerm

// The view as its own SwiftTerm delegate, as `LocalProcessTerminalView` is: what it
// answers goes to the session, and it does for the clipboard what that view does.

extension RelayedTerminalView {
    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        onResize()
    }

    func setTerminalTitle(source: TerminalView, title: String) {}

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        onInput(data)
    }

    func scrolled(source: TerminalView, position: Double) {}

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}

    func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {}

    func clipboardCopy(source: TerminalView, content: Data) {
        guard let text = String(data: content, encoding: .utf8) else {
            return
        }

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func clipboardRead(source: TerminalView) -> Data? {
        NSPasteboard.general.string(forType: .string)?.data(using: .utf8)
    }
}
