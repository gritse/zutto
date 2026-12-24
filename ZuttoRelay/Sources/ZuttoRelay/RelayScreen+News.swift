//
//  RelayScreen+News.swift
//  Zutto
//

import SwiftTerm

// What the headless terminal learns from the output, which the window is told: the
// title, what programs report about themselves, and whether a full-screen program has
// the terminal. And what the session's watchers are told: that the shell said it may
// be in another folder.

nonisolated extension RelayScreen {
    /// The title a program gave the terminal, or `nil` when none did.
    var title: String? {
        host.title
    }

    /// What programs report about themselves with the status protocol, OSC 7501.
    var programStatus: [RelayProgramStatus] {
        host.programStatus
    }

    /// Whether a full-screen program has the terminal, on a screen of its own.
    var isShowingAlternateScreen: Bool {
        terminal.terminalLock.withLock {
            terminal.isCurrentBufferAlternate
        }
    }

    /// What the terminal learned since this was last asked, for the window to be told:
    /// a title, what programs report about themselves, and whether a full-screen
    /// program has the terminal. Empty when nothing of it is new. What programs report
    /// comes with when each state of a record began, which is for the session's
    /// watchers: a window is told the records without.
    ///
    /// That the shell may be in another folder comes first: a shell's script says so
    /// at a prompt in the same breath as it takes its title down, and whoever shows
    /// the folder in the title's place is to have the new one by then.
    func takeNews() -> [RelayOutput] {
        var news: [RelayOutput] = []

        if host.takeDirectoryReport() {
            news.append(.directoryReported)
        }

        if let title = host.takeNewTitle() {
            news.append(.titleChanged(title))
        }

        if let records = host.takeNewProgramStatus() {
            news.append(.programStatusChanged(records))
        }

        let isAlternate = isShowingAlternateScreen

        if isAlternate != toldAlternateScreen {
            toldAlternateScreen = isAlternate
            news.append(.alternateScreenChanged(isAlternate))
        }

        return news
    }
}
