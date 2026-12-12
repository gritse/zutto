//
//  ClipboardAnswer.swift
//  Zutto
//

/// What the person answered on the sheet.
nonisolated enum ClipboardAnswer: Equatable, Sendable {
    /// Nothing is read or written: a read gets an empty clipboard.
    case deny

    /// This once.
    case allow

    /// This once, and every later read, or write, of the tab's without asking, until
    /// Zutto quits, the tab closes or its shell ends.
    case allowForTab
}
