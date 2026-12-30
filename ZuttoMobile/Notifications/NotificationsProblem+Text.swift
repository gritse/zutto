//
//  NotificationsProblem+Text.swift
//  Zutto
//

import Foundation
import ZuttoEngine

extension Notifications.Problem {
    var text: LocalizedStringResource {
        switch self {
        case .denied: "Notifications are turned off for Zutto in Settings."
        case .offline: "This iPhone is offline."
        case .appleSilent: "Apple does not answer. Zutto keeps trying by itself."
        case .serverSilent: "Zutto’s push server does not answer. Zutto keeps trying by itself."
        case .appTooOld: "Update Zutto on this iPhone."
        case .notKept: "This iPhone could not keep the keys. Zutto tries again when you come back."
        case .demo: "This is the demo: its machines are made up and send nothing."
        }
    }
}
