//
//  RelayedTerminalView+Delegate.swift
//  Zutto
//

import AppKit
import SwiftTerm

// The view as its own SwiftTerm delegate, as `LocalProcessTerminalView` is: what it
// answers goes to the session, and what a program asks of the clipboard goes to the
// window (`clipboardAsked`).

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
        reportClipboardWrite(content)
    }

    func clipboardRead(source: TerminalView, selection: String) -> Data? {
        clipboardAsked?(.read(selection: selection))

        return nil
    }

    /// Never asked: SwiftTerm asks the read with its selection, above.
    func clipboardRead(source: TerminalView) -> Data? {
        nil
    }
}
