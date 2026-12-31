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
