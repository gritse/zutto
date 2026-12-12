//
//  ClipboardHandler.swift
//  Zutto
//

import AppKit

/// Reads and writes the clipboard for what a program in a tab asked, as the reducer
/// decided, and types a read's reply into the tab, as typing goes: through the view to
/// its session, or to the shell of a tab that runs its own. A tab without a terminal
/// gets nothing.
final class ClipboardHandler {
    var onAction: (ClipboardAction) -> Void = { _ in }

    private let type: (String, WorkspaceTab.ID) -> Void
    private let focus: (WorkspaceTab.ID) -> Void
    private let pasteboard: NSPasteboard

    /// - Parameters:
    ///   - type: Types text into a tab's terminal, as keys would.
    ///   - focus: Gives the keyboard to a tab's terminal.
    ///   - pasteboard: The clipboard: the system's, or a test's own.
    init(type: @escaping (String, WorkspaceTab.ID) -> Void, focus: @escaping (WorkspaceTab.ID) -> Void, pasteboard: NSPasteboard) {
        self.type = type
        self.focus = focus
        self.pasteboard = pasteboard
    }

    func execute(_ effect: ClipboardEffect) {
        switch effect {
        case .answer(let tab):
            type(text.map(ClipboardReply.with) ?? ClipboardReply.empty, tab)

        case .reply(let tab, let text):
            type(ClipboardReply.with(text), tab)

        case .refuse(let tab):
            type(ClipboardReply.empty, tab)

        case .write(let text):
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)

        case .look(let tab, let number):
            onAction(.looked(tab, number: number, text: text))

        case .focus(let tab):
            focus(tab)
        }
    }

    /// The clipboard's text now, `nil` when it has none.
    private var text: String? {
        pasteboard.string(forType: .string)
    }
}
