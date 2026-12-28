//
//  ClosingText.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What closing would end, as the person is asked: what runs, and a message in the field that was
/// not sent, which goes with its tab.
enum ClosingText {
    static func ofTab(_ question: ClosingQuestion) -> Text {
        switch (question.endsPrograms, question.hasUnsentMessage) {
        case (false, true): Text("The message you did not send goes too.")
        case (true, true): Text("This ends everything that runs there, and the message you did not send goes too.")
        default: Text("This ends everything that runs there.")
        }
    }

    static func ofWorkspaces(_ questions: [ClosingQuestion]) -> Text {
        let count = questions.reduce(0) { $0 + $1.tabs.count }

        return questions.contains(where: \.hasUnsentMessage)
            ? Text("This ends ^[\(count) tab](inflect: true) and everything that runs there. What you did not send there goes too.")
            : Text("This ends ^[\(count) tab](inflect: true) and everything that runs there.")
    }

    /// - Parameter endsAtLogout: Whether the machine ends what runs there at logout, as letting go of it may be one.
    static func ofMachine(hasUnsentMessage: Bool, endsAtLogout: Bool) -> LocalizedStringResource {
        switch (hasUnsentMessage, endsAtLogout) {
        case (false, false): "It goes from this iPhone only. What runs on the machine is not touched."
        case (true, false): "It goes from this iPhone only, with what you did not send to it. What runs on the machine is not touched."
        case (false, true): "It goes from this iPhone only. What runs on the machine may end, as it does when you log out there."
        case (true, true): "It goes from this iPhone only, with what you did not send to it. What runs on the machine may end, as it does when you log out there."
        }
    }
}
