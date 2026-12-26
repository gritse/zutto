//
//  ConnectionNotice.swift
//  Zutto
//

import Foundation
import ZuttoEngine

/// What is said of the connection to a machine that was just added: a symbol, a title
/// and a sentence.
struct ConnectionNotice: Equatable {
    enum Look: Equatable {
        /// Something is under way: a spinner.
        case waiting

        case done
        case question
        case problem
    }

    let look: Look
    let title: LocalizedStringResource
    let text: LocalizedStringResource?

    init(look: Look, title: LocalizedStringResource, text: LocalizedStringResource? = nil) {
        self.look = look
        self.title = title
        self.text = text
    }

    init(_ standing: Standing) {
        switch standing {
        case .connecting(.agent):
            self.init(look: .waiting, title: "Looking for Zutto There…")

        case .connecting:
            self.init(look: .waiting, title: "Connecting…")

        case .updating:
            self.init(look: .waiting, title: "Zutto There Is Updating…")

        case .connected:
            self.init(look: .done, title: "Connected", text: "Its workspaces and tabs are in your list.")

        case .troubled(let trouble) where trouble.kind == .hostKeyUnknown:
            self.init(look: .question, title: "Is This Your Machine?", text: trouble.explanation)

        case .troubled(let trouble):
            self.init(look: .problem, title: "Not Connected", text: trouble.explanation)
        }
    }
}
