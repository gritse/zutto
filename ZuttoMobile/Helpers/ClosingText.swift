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

    static func ofMachine(hasUnsentMessage: Bool) -> Text {
        hasUnsentMessage
            ? Text("It goes from this iPhone only, with what you did not send to it. What runs on the machine is not touched.")
            : Text("It goes from this iPhone only. What runs on the machine is not touched.")
    }
}
