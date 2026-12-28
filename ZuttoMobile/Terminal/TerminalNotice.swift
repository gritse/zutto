//
//  TerminalNotice.swift
//  Zutto
//

import Foundation
import ZuttoEngine

/// What is said over a terminal that cannot be used now, and what can be done about it.
struct TerminalNotice: Equatable {
    enum Action: Equatable {
        case tryAgain, showHere, startAgain
    }

    let title: LocalizedStringResource
    var text: LocalizedStringResource?

    /// Whether it passes by itself: a spinner.
    var isWaiting = false

    var action: Action?

    /// `nil` for a terminal that nothing covers, and for a tab that is gone, whose screen
    /// closes.
    init?(_ cover: TerminalCover?) {
        switch cover {
        case nil, .gone:
            return nil

        case .opening(let isSlow):
            title = "Opening…"
            isWaiting = true
            action = isSlow ? .tryAgain : nil

        case .reconnecting(nil):
            title = "Reconnecting…"
            isWaiting = true

        case .reconnecting(let trouble?):
            title = "Not Connected"
            text = trouble.explanation

            // A Zutto that is newer than this app stays so, however often it is asked.
            action = trouble.kind == .thisAppTooOld ? nil : .tryAgain

        case .shownElsewhere:
            title = "Shown in Another Zutto"
            text = "Showing it here takes it from there, and its program gets this screen's size."
            action = .showHere

        case .ended(let ending):
            title = "Ended"
            text = ending.explanation
            action = .startAgain

        case .failed(let failure):
            title = "Not Opened"
            text = failure.explanation
            action = failure.canTryAgain ? .tryAgain : nil
        }
    }
}
