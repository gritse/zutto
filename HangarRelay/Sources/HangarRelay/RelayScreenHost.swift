//
//  RelayScreenHost.swift
//  Hangar
//

import SwiftTerm

/// What a headless terminal has in place of a window: it keeps what the terminal sends
/// back to the program and what the terminal learns from the output, and tells it how
/// large a cell is.
///
/// A headless terminal is never typed into, so everything it sends is an answer to
/// something the program asked or told it.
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

    /// Whether a title was given, or a status reported, since it was last taken.
    private var hasNewTitle = false
    private var hasNewProgramStatus = false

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

    func send(source: Terminal, data: ArraySlice<UInt8>) {
        sent.append(contentsOf: data)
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
