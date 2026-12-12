//
//  ClipboardAccess.swift
//  Zutto
//

/// What a program in a tab may do with the clipboard through OSC 52, in the words of the
/// `clipboard-read` and `clipboard-write` settings.
nonisolated enum ClipboardAccess: String, CaseIterable, Sendable {
    /// The person is shown what would be read or written, and decides.
    case ask

    /// At once, without asking.
    case allow

    /// Never: a read is answered with an empty clipboard, a write is dropped.
    case deny
}
