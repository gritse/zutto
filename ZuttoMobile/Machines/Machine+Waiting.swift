//
//  Machine+Waiting.swift
//  Zutto
//

import Foundation
import ZuttoEngine

extension Machine {
    /// What is under way with its connection, and `nil` while nothing is: it is
    /// connected, or something only the person can mend is wrong.
    ///
    /// A machine in trouble that is tried again by itself counts as under way all along,
    /// between two tries too: a try can be over in a moment, and would only blink.
    var waiting: LocalizedStringResource? {
        switch standing {
        case .connecting:
            connecting

        case .troubled(let trouble) where trouble.isTriedAgain:
            connecting

        case .updating:
            "Zutto There Is Updating…"

        case .connected, .troubled:
            nil
        }
    }

    /// A list that was told before is there from an earlier connection.
    private var connecting: LocalizedStringResource {
        items == nil ? "Connecting…" : "Reconnecting…"
    }
}
