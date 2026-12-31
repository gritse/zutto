//
//  NotificationRules+Text.swift
//  Zutto
//

#if DEBUG

import Foundation
import ZuttoEngine

extension NotificationRules.Meanwhile {
    var text: LocalizedStringResource {
        switch self {
        case .waits: "Waits Until You Leave"
        case .waitsOnScreen: "Waits If Tab Visible"
        case .tells: "Comes Anyway"
        case .never: "Never Comes"
        }
    }
}

extension NotificationRules.Seen {
    var text: LocalizedStringResource {
        switch self {
        case .never: "Nothing"
        case .byInput: "Key or Mouse"
        case .onScreen: "Tab Visible"
        case .byInputOnScreen: "Both"
        }
    }
}

extension Notifications {
    /// What it means that this phone goes by rules of its own; `nil` while it does not. A dot marks
    /// each of them but those that the page does not know, as from a later app.
    var ownRulesText: LocalizedStringResource? {
        guard hasOwnRules else {
            return nil
        }

        guard rules != .usual else {
            return "Something is changed that this page does not know. Until you go back to the usual, an update of Zutto changes none of the rules."
        }

        return "An orange dot marks what is not as usual. While one rule is changed, an update of Zutto changes none of them."
    }
}

extension NotifyingMachine {
    /// Whether it tells this phone under this name, and has rules and a log to show for it.
    var tellsItself: Bool {
        if case .sameAs = state {
            return false
        }

        return true
    }
}

extension NotifyingMachine.Rules {
    var text: LocalizedStringResource {
        switch self {
        case .has: "Goes by these rules"
        case .hears: "Is being told of them…"
        case .atNextConnection: "Hears of them at the next connection"
        case .tooOld: "Knows no rules: update Zutto there"
        case .notOn: "Not turned on"
        }
    }
}

extension NotificationLog.Problem {
    var text: LocalizedStringResource {
        switch self {
        case .notConnected: "The machine is not connected."
        case .noAnswer: "The machine did not answer."
        case .tooOld: "Zutto there writes no log yet. Update it."
        case .refused(let said): "The machine did not hand it out: \(said)"
        }
    }
}

#endif
