//
//  RelayScreen+News.swift
//  Hangar
//

import SwiftTerm

// What the headless terminal learns from the output, which the window is told: the
// title, what programs report about themselves, and whether a full-screen program has
// the terminal.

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
    /// program has the terminal. Empty when nothing of it is new.
    func takeNews() -> [RelayOutput] {
        var news: [RelayOutput] = []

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
