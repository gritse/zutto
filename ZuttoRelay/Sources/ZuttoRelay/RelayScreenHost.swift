//
//  RelayScreenHost.swift
//  Zutto
//

import SwiftTerm

/// What a headless terminal has in place of a window: it keeps what the terminal sends
/// back to the program and what the terminal learns from the output, and tells it how
/// large a cell is.
///
/// A headless terminal is never typed into, so everything it sends is an answer to
/// something the program asked or told it.
///
/// It never reads or writes a pasteboard, on any machine. A program's clipboard read,
/// OSC 52 with `?`, is the window's to answer, after it asked the person; while no
/// window is there the read is refused with the empty reply (`refusesClipboardReads`),
/// so that the program does not wait for an answer that never comes.
nonisolated final class RelayScreenHost: TerminalDelegate {
    /// What the terminal sent and nobody took yet.
    private var sent: [UInt8] = []

    /// The size of a cell in pixels, as the window told it, or `nil` while it has not.
    var cellSize: (width: Int, height: Int)?

    /// The title a program gave the terminal, or `nil` when none did.
    private(set) var title: String?

    /// What programs report about themselves with the status protocol, OSC 7501, as
    /// the window is told it.
    private(set) var programStatus: [RelayProgramStatus] = []

    /// Whether a clipboard read is answered with the empty reply in its place among
    /// what the terminal sends, as when no window is there to ask the person. Otherwise
    /// it gets no answer here, and goes on to the window.
    var refusesClipboardReads = false

    /// Whether a title was given, or a status reported, since it was last taken.
    private var hasNewTitle = false
    private var hasNewProgramStatus = false

    /// Whether the shell said since it was last taken that it may be in another
    /// folder: its script's signal at a prompt, or a report of the folder, OSC 7.
    private var hasDirectoryReport = false

    /// Hands over what the terminal sent since the last time, and forgets it.
    func takeSent() -> [UInt8] {
        defer {
            sent.removeAll(keepingCapacity: true)
        }

        return sent
    }

    /// The title, if a program gave one since the last time. A title that was given
    /// twice counts, also when it is the same.
    func takeNewTitle() -> String? {
        defer {
            hasNewTitle = false
        }

        return hasNewTitle ? title : nil
    }

    /// What programs report about themselves, if that was reported or dropped since
    /// the last time.
    func takeNewProgramStatus() -> [RelayProgramStatus]? {
        defer {
            hasNewProgramStatus = false
        }

        return hasNewProgramStatus ? programStatus : nil
    }

    /// Whether the shell said since the last time that it may be in another folder.
    /// However often it said so, it is one.
    func takeDirectoryReport() -> Bool {
        defer {
            hasDirectoryReport = false
        }

        return hasDirectoryReport
    }

    /// The shell's script said that the shell is at a prompt (`PromptSignal`).
    func promptSignalled() {
        hasDirectoryReport = true
    }

    /// The person's setup or a program reported a folder, OSC 7. The terminal keeps
    /// what was reported, for a paint; nothing here reads it.
    func hostCurrentDirectoryUpdated(source: Terminal) {
        hasDirectoryReport = true
    }

    func send(source: Terminal, data: ArraySlice<UInt8>) {
        sent.append(contentsOf: data)
    }

    func clipboardReadRequest(source: Terminal, selection: String) -> Bool {
        if refusesClipboardReads {
            sent.append(contentsOf: Self.emptyClipboardReply(selection: ClipboardSelection.sanitized(selection)))
        }

        return true
    }

    /// The answer to a clipboard read that is refused: `OSC 52 ; <selection> ; ST`, an
    /// empty clipboard, which a program takes as an answer and stops waiting. The
    /// selection is one a terminal has (`ClipboardSelection`), never other text.
    static func emptyClipboardReply(selection: String) -> [UInt8] {
        Array("\u{1B}]52;\(selection);\u{1B}\\".utf8)
    }

    func cellSizeInPixels(source: Terminal) -> (width: Int, height: Int)? {
        cellSize
    }

    func setTerminalTitle(source: Terminal, title: String) {
        self.title = title
        hasNewTitle = true
    }

    func programStatusChanged(source: Terminal, records: [TerminalProgramStatus]) {
        programStatus = records.map(RelayProgramStatus.init)
        hasNewProgramStatus = true
    }
}
